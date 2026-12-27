//! Runners outside their guest: what the helper believes of the runner, and what it lets the runner do. The rules run on
//! every system. No test needs bubblewrap, Docker, root or the network.
#![cfg(test)]

mod apple;
mod broker;
mod docker;
mod files;
mod front_end;
#[cfg(target_os = "linux")]
mod linux;
#[cfg(unix)]
mod mac;
mod prerequisite;
mod protocol;
mod sandbox;
mod seatbelt;
mod tart;
mod tunnel;
#[cfg(unix)]
mod unix;

use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{InstanceId, InstanceNaming};
use kinhin_outside::credential::Credential;
use kinhin_outside::layout::Layout;

const RUNNER: &str = "0a1b2c3d-0000-4000-8000-00000000000f";
const SECRET: &str = "s3cr3t\\with\"quotes";

fn instance() -> InstanceId {
    InstanceNaming::default().instance_id("kinhin-1-ab").unwrap()
}

/// A folder with a space, as below "Application Support".
fn layout() -> Layout {
    Layout::new(instance(), "/srv/with space/kinhin-1-ab", "/run/user/1000").unwrap()
}

fn bundle() -> String {
    format!("{{{RUNNER}}}|{RUNNER}|{RUNNER}|client|{SECRET}")
}

fn credential() -> Credential {
    Credential::parse(&bundle()).unwrap()
}

fn log() -> (Log, Arc<LogRedactor>) {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let options = LogOptions::default();
    let (log, _) = Log::new(options, Arc::clone(&redactor), clock, Box::new(std::io::sink()));
    (log, redactor)
}

fn logged(log: &Log) -> Vec<String> {
    log.recent(100).iter().map(|entry| entry.message.clone()).collect()
}
