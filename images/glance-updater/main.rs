//! Resets the checkout in /repo to the main branch of its origin.

use std::{
    error::Error,
    fs::File,
    process::{Command, exit},
};

const REPO: &str = "/repo";

fn git(args: &[&str]) -> Result<(), Box<dyn Error>> {
    let status = Command::new("git")
        .args(["-C", REPO])
        .args(args)
        .status()
        .map_err(|e| format!("git {}: {e}", args.join(" ")))?;
    if !status.success() {
        return Err(format!("git {}: {status}", args.join(" ")).into());
    }
    Ok(())
}

fn update() -> Result<(), Box<dyn Error>> {
    // Wait for a running update instead of skipping, because it may have fetched
    // before the latest push. The kernel drops the lock when this exits.
    let dir = File::open(REPO).map_err(|e| format!("open {REPO}: {e}"))?;
    dir.lock().map_err(|e| format!("lock {REPO}: {e}"))?;

    // Give up on a stalled fetch, so it can't block later updates.
    git(&[
        "-c",
        "http.lowSpeedLimit=1",
        "-c",
        "http.lowSpeedTime=60",
        "fetch",
        "origin",
        "main",
    ])?;
    git(&["reset", "--hard", "FETCH_HEAD"])
}

fn main() {
    if let Err(error) = update() {
        eprintln!("{error}");
        exit(1);
    }
}
