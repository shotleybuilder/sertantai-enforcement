//! HTTP to HSE, one request at a time, paced, with the error policy:
//! - 403, 429, or a 200 that isn't JSON (HSE's front door serves block and challenge
//!   pages as HTML): `Blocked`. The run stops; nothing is retried.
//! - 5xx, timeouts, connection errors: retried after each delay in `retry_delays`,
//!   then `Failed`.
//! - Any other non-200: `Skip`.
//!
//! Every request is logged (time, status, bytes, elapsed, `x-azure-ref`, URL).

use std::fs::{File, OpenOptions};
use std::io::Write;
use std::path::Path;
use std::thread::sleep;
use std::time::{Duration, Instant};

use crate::store::now_rfc3339;

pub const USER_AGENT: &str = concat!("sertantai-enforcement-hse-pull/", env!("CARGO_PKG_VERSION"));

#[derive(Debug)]
pub enum FetchError {
    /// HSE refused or challenged the request: stop the run.
    Blocked {
        status: u16,
        azure_ref: String,
        url: String,
    },
    /// A 4xx other than 403/429: record and go on.
    Skip { status: u16 },
    /// 5xx or network errors after the retries.
    Failed { reason: String },
    /// The run's request cap is reached.
    Capped,
}

pub struct Options {
    pub pace: Duration,
    pub timeout: Duration,
    pub retry_delays: Vec<Duration>,
    pub max_requests: u32,
}

impl Default for Options {
    fn default() -> Self {
        Options {
            pace: Duration::from_secs(3),
            timeout: Duration::from_secs(30),
            retry_delays: vec![Duration::from_secs(10), Duration::from_secs(30)],
            max_requests: 1500,
        }
    }
}

pub struct Client {
    agent: ureq::Agent,
    opts: Options,
    last: Option<Instant>,
    pub requests: u32,
    log: File,
}

enum Attempt {
    Ok(Vec<u8>),
    Retry(String),
    Final(FetchError),
}

impl Client {
    pub fn new(opts: Options, log_path: &Path) -> std::io::Result<Client> {
        let config = ureq::Agent::config_builder()
            .http_status_as_error(false)
            .timeout_global(Some(opts.timeout))
            .user_agent(USER_AGENT)
            .build();
        let log = OpenOptions::new()
            .create(true)
            .append(true)
            .open(log_path)?;
        Ok(Client {
            agent: config.into(),
            opts,
            last: None,
            requests: 0,
            log,
        })
    }

    pub fn capped(&self) -> bool {
        self.requests >= self.opts.max_requests
    }

    /// GET `url`; the body on a 200 with JSON.
    pub fn get(&mut self, url: &str) -> Result<Vec<u8>, FetchError> {
        let mut delays = self.opts.retry_delays.clone().into_iter();
        loop {
            if self.capped() {
                return Err(FetchError::Capped);
            }
            match self.attempt(url) {
                Attempt::Ok(body) => return Ok(body),
                Attempt::Final(e) => return Err(e),
                Attempt::Retry(reason) => match delays.next() {
                    Some(d) => sleep(d),
                    None => return Err(FetchError::Failed { reason }),
                },
            }
        }
    }

    fn attempt(&mut self, url: &str) -> Attempt {
        if let Some(last) = self.last {
            let since = last.elapsed();
            if since < self.opts.pace {
                sleep(self.opts.pace - since);
            }
        }
        self.last = Some(Instant::now());
        self.requests += 1;
        let at = now_rfc3339();
        let started = Instant::now();
        match self.agent.get(url).call() {
            Ok(mut resp) => {
                let status = resp.status().as_u16();
                let azure_ref = resp
                    .headers()
                    .get("x-azure-ref")
                    .and_then(|v| v.to_str().ok())
                    .unwrap_or("")
                    .to_string();
                let body = resp
                    .body_mut()
                    .with_config()
                    .limit(64 * 1024 * 1024)
                    .read_to_vec();
                match body {
                    Ok(body) => {
                        self.log_line(
                            &at,
                            status.to_string(),
                            body.len(),
                            started,
                            &azure_ref,
                            url,
                        );
                        classify(status, body, azure_ref, url)
                    }
                    Err(e) => {
                        self.log_line(
                            &at,
                            format!("{status}-body-error"),
                            0,
                            started,
                            &azure_ref,
                            url,
                        );
                        Attempt::Retry(format!("reading the body: {e}"))
                    }
                }
            }
            Err(e) => {
                self.log_line(&at, "error".into(), 0, started, "", url);
                Attempt::Retry(e.to_string())
            }
        }
    }

    fn log_line(
        &mut self,
        at: &str,
        status: String,
        bytes: usize,
        started: Instant,
        azure_ref: &str,
        url: &str,
    ) {
        let line = format!(
            "{} {} {}B {}ms ref={} {}\n",
            at,
            status,
            bytes,
            started.elapsed().as_millis(),
            if azure_ref.is_empty() { "-" } else { azure_ref },
            url
        );
        let _ = self.log.write_all(line.as_bytes());
    }

    pub fn note(&mut self, msg: &str) {
        let _ = self
            .log
            .write_all(format!("{} # {msg}\n", now_rfc3339()).as_bytes());
    }
}

fn classify(status: u16, body: Vec<u8>, azure_ref: String, url: &str) -> Attempt {
    match status {
        200 if serde_json::from_slice::<serde::de::IgnoredAny>(&body).is_ok() => Attempt::Ok(body),
        200 | 403 | 429 => Attempt::Final(FetchError::Blocked {
            status,
            azure_ref,
            url: url.into(),
        }),
        500..=599 => Attempt::Retry(format!("HTTP {status}")),
        _ => Attempt::Final(FetchError::Skip { status }),
    }
}
