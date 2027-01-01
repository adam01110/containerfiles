//! Prepares the command that starts the program.

use crate::{Result, config::config};
use std::{ffi::OsString, path::Path, process::Command};

/// Returns the variables that have the prefix and a value.
fn with_prefix(
    prefix: &str,
    environment: impl IntoIterator<Item = (OsString, OsString)>,
) -> Result<Vec<(String, String)>> {
    let prefix = format!("{prefix}_");
    let mut variables = Vec::new();

    for (name, value) in environment {
        let Some(name) = name.to_str().filter(|n| n.starts_with(&prefix)) else {
            continue;
        };

        let value = value
            .into_string()
            .ok()
            .ok_or_else(|| format!("{name} is not valid UTF-8"))?;

        // Compose sets a variable to an empty string if the one it refers to is unset.
        if !value.is_empty() {
            variables.push((name.to_owned(), value));
        }
    }

    Ok(variables)
}

/// Returns the command that starts the program with its config.
pub fn command(
    prefix: &str,
    table: &str,
    program: &str,
    arguments: &[String],
    environment: impl IntoIterator<Item = (OsString, OsString)>,
    file: impl Fn(&str, &str) -> Result<String>,
) -> Result<Command> {
    let path_variable = format!("{prefix}_CONFIG");
    let mut variables = with_prefix(prefix, environment)?;
    let path = variables
        .iter()
        .position(|(name, _)| *name == path_variable)
        .map(|index| variables.remove(index).1);

    let (toml, used) = config(table, &variables, &file)?;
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

        command.args(["--config", &file("config.toml", &toml)?]);
        command.env_remove(path_variable);
    } else if let Some(path) = path.filter(|_| !has_argument) {
        command.args(["--config", &path]);
    }

    // The config has these now, and some are secret.
    for name in &used {
        command.env_remove(name);
    }
    command.args(arguments);

    Ok(command)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{ffi::OsStr, os::unix::ffi::OsStringExt};

    const TABLE: &str = "
        APP_LISTEN native
        APP_LOG_FORMAT log.format string
        APP_HOSTS hosts list
    ";

    /// Returns the arguments of the command, and the variables it removes.
    fn start(
        arguments: &[&str],
        environment: &[(&str, &str)],
    ) -> Result<(Vec<String>, Vec<String>)> {
        let arguments: Vec<_> = arguments.iter().map(|a| (*a).to_owned()).collect();
        let environment = environment.iter().map(|(n, v)| (n.into(), v.into()));

        let command = command(
            "APP",
            TABLE,
            "app",
            &arguments,
            environment,
            |name, content| Ok(format!("/file/{name}/{content}")),
        )?;

        let text = |s: &OsStr| s.to_string_lossy().into_owned();
        Ok((
            command.get_args().map(text).collect(),
            command.get_envs().map(|(name, _)| text(name)).collect(),
        ))
    }

    #[test]
    fn passes_generated_config() {
        let (arguments, removed) = start(
            &["serve"],
            &[
                ("APP_CONFIG", "/missing/config.toml"),
                ("APP_HOSTS", "a"),
                ("APP_LISTEN", ":1"),
                ("APP_LOG_FORMAT", ""),
                ("APPLE", "x"),
            ],
        )
        .unwrap();

        assert_eq!(
            arguments,
            ["--config", "/file/config.toml/hosts = [\"a\"]\n", "serve"]
        );
        assert_eq!(removed, ["APP_CONFIG", "APP_HOSTS"]);
    }

    #[test]
    fn passes_config_path() {
        let environment = [("APP_CONFIG", "/config.toml"), ("APP_LISTEN", ":1")];

        for (arguments, expected) in [
            (vec!["serve"], vec!["--config", "/config.toml", "serve"]),
            (vec!["--config=/other"], vec!["--config=/other"]),
            (vec!["-c", "/other"], vec!["-c", "/other"]),
        ] {
            let (arguments, removed) = start(&arguments, &environment).unwrap();
            assert_eq!(arguments, expected);
            assert!(removed.is_empty(), "{removed:?}");
        }
    }

    #[test]
    fn rejects_two_configs() {
        let error = start(&["--config", "/other"], &[("APP_HOSTS", "a")]).unwrap_err();
        assert_eq!(
            error.to_string(),
            "APP_HOSTS is set, so --config can't be used"
        );

        // Any path that exists will do.
        let error = start(&[], &[("APP_HOSTS", "a"), ("APP_CONFIG", "/")]).unwrap_err();
        assert_eq!(
            error.to_string(),
            "APP_HOSTS is set, but there's also a config file at /"
        );
    }

    #[test]
    fn rejects_invalid_utf8() {
        let value = OsString::from_vec(vec![0xff]);
        let error = with_prefix("APP", [("APP_HOSTS".into(), value)]).unwrap_err();
        assert_eq!(error.to_string(), "APP_HOSTS is not valid UTF-8");
    }
}
