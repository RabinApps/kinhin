//! The log: `LogRingTests`, `LogHostileMessageTests`, `RotatingLogFileTests` and the local part of `TelemetryLogTests` in
//! Swift.
#![cfg(test)]

mod entries;
mod lines;
mod rotating_file;
mod writing;

use std::fs;
use std::io::{self, Write};
use std::path::Path;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::Clock;
use kinhin_core::log::{Log, LogOptions, LogWriter, Zone};
use kinhin_core::redact::LogRedactor;

/// 2026-12-24 12:30:45.678 UTC, for ever.
struct StoppedClock;

impl Clock for StoppedClock {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_millis(1_798_115_445_678)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

/// A standard error that a test can read.
#[derive(Clone, Default)]
struct Screen(Arc<Mutex<Vec<u8>>>);

impl Screen {
    fn text(&self) -> String {
        String::from_utf8(self.0.lock().unwrap().clone()).unwrap()
    }
}

impl Write for Screen {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        self.0.lock().unwrap().write(data)
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

fn options() -> LogOptions {
    LogOptions {
        zone: Zone::utc(),
        ..LogOptions::default()
    }
}

/// A log whose redactor knows `secrets`.
fn log_with(options: LogOptions, secrets: &[&str], stderr: impl Write + Send + 'static) -> (Log, LogWriter) {
    let redactor = LogRedactor::new().unwrap();
    for secret in secrets {
        redactor.register_secret(secret);
    }
    Log::new(options, Arc::new(redactor), Arc::new(StoppedClock), Box::new(stderr))
}

/// What `use_log` leaves on standard error.
fn written(options: LogOptions, secrets: &[&str], use_log: impl FnOnce(&Log)) -> String {
    let screen = Screen::default();
    let (log, writer) = log_with(options, secrets, screen.clone());
    use_log(&log);
    log.close();
    writer.run();
    screen.text()
}

fn read(path: &Path) -> String {
    fs::read_to_string(path).unwrap()
}
