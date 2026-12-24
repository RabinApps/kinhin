//! Records of the instance ledger that Swift wrote while it ran a task in Docker, in `tests/swift`. They were made on
//! Linux with a debug build of `kinhin` at commit 237a9abe: `kinhin task run` for a task with `runtime: docker`, once
//! with a free slot (`lease.json`) and once behind another instance with `max_runners: 1` (`ticket.json`). Unlike the
//! samples in `Tests/Fixtures/state`, their dates have fractions of a millisecond.
#![cfg(unix)]
#![cfg(test)]

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeId, Timestamp};
use kinhin_runtimes::{InstanceLedger, Lease};
use tempfile::tempdir;

const RUNNING: &str = "kinhintask-7663ab37-1";
const WAITING: &str = "kinhintask-8572b0bd-1";

/// Swift writes the milliseconds as a double.
fn at_millis(millis: f64) -> Timestamp {
    Timestamp::from_unix_seconds(millis / 1_000.0).unwrap()
}

#[test]
fn a_task_of_swift_counts_while_it_lives_and_is_taken_over_afterwards() {
    let directory = tempdir().unwrap();
    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/swift");
    let place = |folder: &str, name: &str, fixture: &str| {
        let path = directory.path().join(folder).join(format!("{name}.json"));
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::copy(fixtures.join(fixture), &path).unwrap();
        FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap()
    };
    let owners = [
        place("leases", RUNNING, "lease.json"),
        place("waiting", WAITING, "ticket.json"),
    ];

    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::sink()));
    let ledger = InstanceLedger::new(directory.path().to_owned(), Arc::new(SystemOs), log);
    let lease = Lease {
        name: RUNNING.to_owned(),
        runtime: RuntimeId::Docker,
        is_mac_os: false,
        since: at_millis(1_798_095_118_975.047_6),
    };
    assert_eq!(ledger.live().unwrap(), std::slice::from_ref(&lease));
    assert_eq!(ledger.take_over_dead(|_| true).unwrap(), []);
    let (ticket, blockage) = ledger.first_waiting_task(&[]).unwrap().unwrap();
    assert_eq!((&*ticket.name, ticket.is_mac_os, ticket.total), (WAITING, false, 1));
    assert_eq!(ticket.since, at_millis(1_798_095_125_197.871));
    assert!(blockage.is_some(), "the lease has the only slot");

    drop(owners);
    assert_eq!(ledger.first_waiting_task(&[]).unwrap(), None);
    assert_eq!(ledger.take_over_dead(|_| true).unwrap(), [lease]);
}
