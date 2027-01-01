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

mod config;
mod launch;
mod toml;

use std::{
    env,
    error::Error,
    fs::{self, File},
    io::{ErrorKind, Write},
    os::unix::{fs::OpenOptionsExt, process::CommandExt},
    process::exit,
};

type Result<T> = std::result::Result<T, Box<dyn Error>>;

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

fn run() -> Result<()> {
    let arguments: Vec<String> = env::args().skip(1).collect();
    let [prefix, table, program, arguments @ ..] = arguments.as_slice() else {
        return Err("usage: env-config <prefix> <table> <program> [arguments]...".into());
    };

    let table = fs::read_to_string(table)?;
    let mut command = launch::command(
        prefix,
        &table,
        program,
        arguments,
        env::vars_os(),
        memory_file,
    )?;

    Err(format!("{program}: {}", command.exec()).into())
}

fn main() {
    if let Err(error) = run() {
        eprintln!("env-config: {error}");
        exit(1);
    }
}
