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

fn check(url: &str) -> Result<(), Box<dyn Error>> {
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
    thread::spawn(move || {
        let result = env::var("HEALTHCHECK_URL")
            .map_err(|e| format!("HEALTHCHECK_URL: {e}"))
            .and_then(|url| check(&url).map_err(|e| e.to_string()));
        sender.send(result)
    });
    let result = receiver
        .recv_timeout(TIMEOUT)
        .unwrap_or_else(|_| Err("timed out".into()));
    if let Err(error) = result {
        eprintln!("{error}");
        exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::TcpListener;

    /// Checks a server that gives this response, and returns the result and the request line.
    fn check_response(response: &'static str) -> (Result<(), String>, String) {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let address = listener.local_addr().unwrap();

        let server = thread::spawn(move || {
            let (mut stream, _) = listener.accept().unwrap();
            let mut lines = BufReader::new(stream.try_clone().unwrap()).lines();
            let request = lines.next().unwrap().unwrap();
            // Read the headers too, because closing with unread data resets the connection.
            lines.find(|line| line.as_ref().unwrap().is_empty());
            stream.write_all(response.as_bytes()).unwrap();
            request
        });

        let result = check(&format!("http://{address}/health?a=b")).map_err(|e| e.to_string());
        (result, server.join().unwrap())
    }

    #[test]
    fn accepts_success() {
        let (result, request) = check_response("HTTP/1.1 204 No Content\r\n\r\n");
        assert_eq!(result, Ok(()));
        assert_eq!(request, "GET /health?a=b HTTP/1.1");
    }

    #[test]
    fn rejects_other_responses() {
        for (response, expected) in [
            ("HTTP/1.1 302 Found\r\n\r\n", "HTTP/1.1 302 Found"),
            ("HTTP/1.0 503 Busy\r\n\r\n", "HTTP/1.0 503 Busy"),
            ("SSH-2.0-x\r\n", "the response is not HTTP"),
            ("", "the response is not HTTP"),
        ] {
            let (result, _) = check_response(response);
            assert_eq!(result, Err(expected.to_owned()));
        }
    }

    #[test]
    fn rejects_other_schemes() {
        let error = check("https://localhost/").unwrap_err().to_string();
        assert_eq!(error, "HEALTHCHECK_URL has to start with http://");
    }
}
