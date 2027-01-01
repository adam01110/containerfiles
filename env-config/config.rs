//! Turns variables into a config file, as the table says.

use crate::{
    Result,
    toml::{Table, quote},
};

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

/// The pattern of a variable, with its key and type unless it's `native`.
type Line<'a> = (&'a str, Option<(&'a str, &'a str)>);

fn parse(table: &str) -> Result<Vec<Line<'_>>> {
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

    Ok(lines)
}

fn is_literal(value: &str) -> bool {
    value.parse::<bool>().is_ok()
        || value.parse::<i64>().is_ok()
        || value.parse::<f64>().is_ok_and(f64::is_finite)
}

fn list(value: &str) -> String {
    let items = value.split(',').map(str::trim).filter(|s| !s.is_empty());
    format!("[{}]", items.map(quote).collect::<Vec<_>>().join(", "))
}

/// Returns the value of a variable as TOML.
fn convert(
    kind: &str,
    name: &str,
    value: &str,
    file: impl Fn(&str, &str) -> Result<String>,
) -> Result<String> {
    match kind {
        "string" => Ok(quote(value)),
        "literal" if is_literal(value.trim()) => Ok(value.trim().to_owned()),
        "literal" => Err(format!("{name} has to be a number, true or false").into()),
        "list" => Ok(list(value)),
        "content" => file(name, value).map(|path| quote(&path)),
        _ => Err(format!("bad type in the table: {kind}").into()),
    }
}

/// Returns the config, and the names of the variables in it.
pub fn config(
    table: &str,
    variables: &[(String, String)],
    file: impl Fn(&str, &str) -> Result<String>,
) -> Result<(String, Vec<String>)> {
    let lines = parse(table)?;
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

        let key = numbers
            .iter()
            .fold(key.to_owned(), |key, number| key.replacen('*', number, 1));
        root.set(&key, convert(kind, name, value, &file)?);
        used.push(name.clone());
    }

    let mut out = String::new();
    root.render("", &mut out);

    Ok((out, used))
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

    #[test]
    fn rejects_bad_tables() {
        for (table, expected) in [
            ("APP_KEY key", "bad line in the table: APP_KEY key"),
            ("APP_KEY key number", "bad type in the table: number"),
        ] {
            let variables = [("APP_KEY".to_owned(), "1".to_owned())];
            let error = config(table, &variables, |_, _| Ok(String::new())).unwrap_err();
            assert_eq!(error.to_string(), expected);
        }
    }
}
