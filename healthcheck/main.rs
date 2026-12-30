//! Exits with an error unless `HEALTHCHECK_URL` returns a 2xx status.
//! It only speaks plain HTTP and doesn't follow redirects.

use std::{
    env,
    error::Error,
    io::{BufRead, BufReader, Read, Write},
    net::TcpStream,
    process::exit,
    sync::mpsc,
    thread,
    time::Duration,
};

const TIMEOUT: Duration = Duration::from_secs(5);

fn check() -> Result<(), Box<dyn Error>> {
    let url = env::var("HEALTHCHECK_URL").map_err(|e| format!("HEALTHCHECK_URL: {e}"))?;
    let rest = url
        .strip_prefix("http://")
        .ok_or("HEALTHCHECK_URL has to start with http://")?;
    let (host, path) = rest.split_once('/').unwrap_or((rest, ""));
    let has_port = host
        .rsplit_once(':')
        .is_some_and(|(_, port)| port.parse::<u16>().is_ok());
    let address = if has_port {
        host.to_owned()
    } else {
        format!("{host}:80")
    };

    let mut stream = TcpStream::connect(address)?;
    let request = format!("GET /{path} HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n\r\n");
    stream.write_all(request.as_bytes())?;

    let mut line = String::new();
    BufReader::new(stream.take(1024)).read_line(&mut line)?;
    let status = line
        .strip_prefix("HTTP/1.")
        .and_then(|rest| rest.split_whitespace().nth(1))
        .and_then(|code| code.parse::<u16>().ok())
        .ok_or("the response is not HTTP")?;
    if !(200..300).contains(&status) {
        return Err(line.trim_end().into());
    }
    Ok(())
}

fn main() {
    // Socket timeouts apply to each call, so a thread is what limits the whole check.
    let (sender, receiver) = mpsc::channel();
    thread::spawn(move || sender.send(check().map_err(|e| e.to_string())));
    let result = receiver
        .recv_timeout(TIMEOUT)
        .unwrap_or_else(|_| Err("timed out".into()));
    if let Err(error) = result {
        eprintln!("{error}");
        exit(1);
    }
}
