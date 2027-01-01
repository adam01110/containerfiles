//! Starts a program that only reads a TOML file with a config from environment variables.
//!
//! Usage: `env-config <prefix> <table> <program> [arguments]...`
//!
//! Each line of the table has a variable, its key in the config file and its type. A `*`
//! stands for a number, which becomes the position in an array of tables. The types are:
//!
//! - `string`, which also covers durations and enums
//! - `literal`, a number or boolean
//! - `list`, strings separated by commas
//! - `content`, for keys that want a path: the value is what the file contains
//!
//! Variables with the prefix that aren't in the table are errors. `native`, without a key,
//! marks the ones the program reads itself. `<prefix>_CONFIG` is the path of a config file to
//! use instead of the variables.

use std::{
    collections::BTreeMap,
    env,
    error::Error,
    fs::{self, File},
    io::{ErrorKind, Write},
    os::unix::{fs::OpenOptionsExt, process::CommandExt},
    path::Path,
    process::{Command, exit},
};

type Result<T> = std::result::Result<T, Box<dyn Error>>;

#[derive(Default)]
struct Table {
    values: BTreeMap<String, String>,
    tables: BTreeMap<String, Self>,
    arrays: BTreeMap<String, BTreeMap<u32, Self>>,
}

impl Table {
    /// Sets a dotted key, in which a number follows the name of an array.
    fn set(&mut self, key: &str, value: String) {
        let Some((name, rest)) = key.split_once('.') else {
            self.values.insert(key.to_owned(), value);
            return;
        };

        if let Some((index, rest)) = rest.split_once('.')
            && let Ok(index) = index.parse()
        {
            let array = self.arrays.entry(name.to_owned()).or_default();
            array.entry(index).or_default().set(rest, value);
        } else {
            let table = self.tables.entry(name.to_owned()).or_default();
            table.set(rest, value);
        }
    }

    fn render(&self, path: &str, out: &mut String) {
        for (key, value) in &self.values {
            out.extend([key, " = ", value, "\n"]);
        }

        for (name, table) in &self.tables {
            out.extend(["[", path, name, "]\n"]);
            table.render(&format!("{path}{name}."), out);
        }

        for (name, array) in &self.arrays {
            for table in array.values() {
                out.extend(["[[", path, name, "]]\n"]);
                table.render(&format!("{path}{name}."), out);
            }
        }
    }
}

fn quote(value: &str) -> String {
    let mut out = String::from('"');

    for c in value.chars() {
        match c {
            '"' | '\\' => out.extend(['\\', c]),
            c if c.is_control() => out.extend(format!("\\u{:04X}", u32::from(c)).chars()),
            c => out.push(c),
        }
    }

    out + "\""
}

/// Returns the numbers in place of each `*`, or `None` if the name doesn't match.
fn numbers<'a>(pattern: &str, name: &'a str) -> Option<Vec<&'a str>> {
    if pattern.split('_').count() != name.split('_').count() {
        return None;
    }

    let mut found = Vec::new();
    for (expected, part) in pattern.split('_').zip(name.split('_')) {
        if expected == "*" {
            // Without this, 1 and 01 would be the same entry.
            part.parse::<u32>().ok().filter(|n| n.to_string() == part)?;
            found.push(part);
        } else if expected != part {
            return None;
        }
    }

    Some(found)
}

/// Puts the content in a private file in memory, and returns its path. `/dev/shm` is writable
/// even when the root filesystem is read-only.
fn memory_file(name: &str, content: &str) -> Result<String> {
    let path = format!("/dev/shm/env-config-{name}");

    let write = || {
        // Replace the file from before a restart.
        fs::remove_file(&path).or_else(|e| match e.kind() {
            ErrorKind::NotFound => Ok(()),
            _ => Err(e),
        })?;

        let mut options = File::options();
        options.write(true).create_new(true).mode(0o600);
        options.open(&path)?.write_all(content.as_bytes())
    };

    write().map_err(|e| format!("{path}: {e}"))?;

    Ok(path)
}

/// Returns the config, and the names of the variables in it.
fn config(
    table: &str,
    variables: &[(String, String)],
    file: impl Fn(&str, &str) -> Result<String>,
) -> Result<(String, Vec<String>)> {
    let mut lines = Vec::new();
    for line in table.lines() {
        let words: Vec<_> = line.split_whitespace().collect();
        match *words {
            [] => {}
            [first, ..] if first.starts_with('#') => {}
            [pattern, "native"] => lines.push((pattern, None)),
            [pattern, key, kind] => lines.push((pattern, Some((key, kind)))),
            _ => return Err(format!("bad line in the table: {line}").into()),
        }
    }
    let mut root = Table::default();
    let mut used = Vec::new();
    for (name, value) in variables {
        let (setting, numbers) = lines
            .iter()
            .find_map(|(pattern, setting)| Some((setting, numbers(pattern, name)?)))
            .ok_or_else(|| format!("{name} is not a setting"))?;
        let Some((key, kind)) = *setting else {
            continue;
        };
        let value = match kind {
            "string" => quote(value),
            "literal" => {
                let value = value.trim();
                let valid = value.parse::<bool>().is_ok()
                    || value.parse::<i64>().is_ok()
                    || value.parse::<f64>().is_ok_and(f64::is_finite);
                if !valid {
                    return Err(format!("{name} has to be a number, true or false").into());
                }
                value.to_owned()
            }
            "list" => {
                let items = value.split(',').map(str::trim).filter(|s| !s.is_empty());
                format!("[{}]", items.map(quote).collect::<Vec<_>>().join(", "))
            }
            "content" => quote(&file(name, value)?),
            _ => return Err(format!("bad type in the table: {kind}").into()),
        };
        let mut key = key.to_owned();
        for number in numbers {
            key = key.replacen('*', number, 1);
        }
        root.set(&key, value);
        used.push(name.clone());
    }
    let mut out = String::new();
    root.render("", &mut out);
    Ok((out, used))
}

fn run() -> Result<()> {
    let arguments: Vec<String> = env::args().skip(1).collect();
    let [prefix, table, program, arguments @ ..] = arguments.as_slice() else {
        return Err("usage: env-config <prefix> <table> <program> [arguments]...".into());
    };
    let path_variable = format!("{prefix}_CONFIG");
    let mut variables = Vec::new();
    for (name, value) in env::vars_os() {
        let Some(name) = name
            .to_str()
            .filter(|n| n.starts_with(&format!("{prefix}_")))
        else {
            continue;
        };
        let value = value
            .into_string()
            .ok()
            .ok_or_else(|| format!("{name} is not valid UTF-8"))?;
        // Compose sets a variable to an empty string if the one it refers to is unset.
        if name != path_variable && !value.is_empty() {
            variables.push((name.to_owned(), value));
        }
    }

    let (toml, used) = config(&fs::read_to_string(table)?, &variables, memory_file)?;
    let path = env::var(&path_variable).ok().filter(|p| !p.is_empty());
    let has_argument = arguments
        .iter()
        .any(|a| a.starts_with("--config") || a == "-c" || a == "-f");

    let mut command = Command::new(program);
    if let Some(name) = used.first() {
        if has_argument {
            return Err(format!("{name} is set, so --config can't be used").into());
        }
        if let Some(path) = path.filter(|p| Path::new(p).exists()) {
            return Err(format!("{name} is set, but there's also a config file at {path}").into());
        }
        command.args(["--config", &memory_file("config.toml", &toml)?]);
        command.env_remove(path_variable);
    } else if let Some(path) = path.filter(|_| !has_argument) {
        command.args(["--config", &path]);
    }
    // The config has these now, and some are secret.
    for name in &used {
        command.env_remove(name);
    }
    Err(format!("{program}: {}", command.args(arguments).exec()).into())
}

fn main() {
    if let Err(error) = run() {
        eprintln!("env-config: {error}");
        exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const TABLE: &str = "
        # comment
        APP_LISTEN native
        APP_LOG_FORMAT log.format string
        APP_CACHE_HEDGE_DELAY cache.hedge.delay string
        APP_KEY key-file content
        APP_HOSTS hosts list
        APP_UPSTREAM_*_URL upstreams.*.url string
        APP_UPSTREAM_*_PRIORITY upstreams.*.priority literal
        APP_UPSTREAM_*_FILTER_*_PATTERN upstreams.*.filters.*.pattern string
    ";

    fn render(variables: &[(&str, &str)]) -> Result<String> {
        let variables: Vec<_> = variables
            .iter()
            .map(|(n, v)| ((*n).to_owned(), (*v).to_owned()))
            .collect();

        Ok(config(TABLE, &variables, |name, content| {
            Ok(format!("/file/{name}/{content}"))
        })?
        .0)
    }

    #[test]
    fn renders_every_type() {
        let toml = render(&[
            ("APP_LISTEN", ":1"),
            ("APP_LOG_FORMAT", "a\"b\\c\nd"),
            ("APP_CACHE_HEDGE_DELAY", "1s"),
            ("APP_KEY", "k"),
            ("APP_HOSTS", "a, b,"),
        ]);

        assert_eq!(
            toml.unwrap(),
            "hosts = [\"a\", \"b\"]\nkey-file = \"/file/APP_KEY/k\"\n[cache]\n[cache.hedge]\n\
             delay = \"1s\"\n[log]\nformat = \"a\\\"b\\\\c\\u000Ad\"\n"
        );
    }

    #[test]
    fn sorts_entries_by_number() {
        let toml = render(&[
            ("APP_UPSTREAM_10_URL", "ten"),
            ("APP_UPSTREAM_2_FILTER_1_PATTERN", "x"),
            ("APP_UPSTREAM_2_URL", "two"),
            ("APP_UPSTREAM_2_PRIORITY", "-5"),
        ]);

        assert_eq!(
            toml.unwrap(),
            "[[upstreams]]\npriority = -5\nurl = \"two\"\n[[upstreams.filters]]\n\
             pattern = \"x\"\n[[upstreams]]\nurl = \"ten\"\n"
        );
    }

    #[test]
    fn rejects_bad_variables() {
        for (name, value) in [
            ("APP_UPSTREAM_1_ULR", "x"),
            ("APP_UPSTREAM_URL", "x"),
            ("APP_UPSTREAM_01_URL", "x"),
            ("APP_UPSTREAM_1_PRIORITY", "1\nurl = \"x\""),
            ("APP_UPSTREAM_1_PRIORITY", "high"),
        ] {
            let error = render(&[(name, value)]).unwrap_err().to_string();
            assert!(error.contains(name), "{error}");
        }
    }
}
