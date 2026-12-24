//! The ledger against a program that is not ours, as a Swift engine is not. In a file of its own: between `fork` and
//! `exec` a child holds every lock of its parent, so starting one would disturb the other tests of the ledger.
#![cfg(target_os = "linux")]
#![cfg(test)]

use std::fs;
use std::io::{self, BufRead, BufReader, ErrorKind};
use std::path::Path;
use std::process::{Child, Command, Stdio};
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeId, Timestamp};
use kinhin_runtimes::{InstanceLedger, Lease, LedgerError};
use tempfile::tempdir;

const NAME: &str = "kinhin-1797000000-a1b2";

fn ledger(directory: &Path) -> InstanceLedger {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::sink()));
    InstanceLedger::new(directory.to_path_buf(), Arc::new(SystemOs), log)
}

/// A process that holds `path` locked until it is killed.
fn holder(path: &Path) -> Child {
    // --no-fork: the process that holds the lock is the one to kill. `cat` waits on a pipe that stays open.
    let mut child = Command::new("flock")
        .args(["--exclusive", "--no-fork"])
        .arg(path)
        .args(["sh", "-c", "echo locked; exec cat"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut line = String::new();
    BufReader::new(child.stdout.take().unwrap())
        .read_line(&mut line)
        .unwrap();
    assert_eq!(line, "locked\n");
    child
}

fn end(mut child: Child) {
    child.kill().unwrap();
    child.wait().unwrap();
}

/// One test, because two would disturb each other.
#[test]
fn a_lease_belongs_to_the_process_that_has_it_locked() {
    let root = tempdir().unwrap();
    let leases = root.path().join("leases");
    let path = leases.join(format!("{NAME}.json"));
    fs::create_dir(&leases).unwrap();
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state/lease.json");
    fs::copy(fixture, &path).unwrap();
    let ours = ledger(root.path());
    let lease = Lease {
        name: NAME.to_owned(),
        runtime: RuntimeId::Tart,
        is_mac_os: true,
        since: Timestamp::from_unix_seconds(1_797_000_000.0).unwrap(),
    };

    // Theirs, while they live.
    let owner = holder(&path);
    assert_eq!(ours.live().unwrap(), std::slice::from_ref(&lease));
    assert_eq!(ours.take_over_dead(|_| true).unwrap(), []);
    let refused = ours.hold(&lease).unwrap_err();
    assert!(matches!(refused, LedgerError::Write { source, .. } if source.kind() == ErrorKind::WouldBlock));

    // Killed, so ours to clean up after, and nobody else's.
    end(owner);
    assert_eq!(ours.live().unwrap(), []);
    assert_eq!(ours.take_over_dead(|_| true).unwrap(), [lease]);
    let is_free = || {
        let flock = Command::new("flock").arg("--nonblock").arg(&path).arg("true").status();
        flock.unwrap().success()
    };
    let child = Command::new("cat").stdin(Stdio::piped()).spawn().unwrap();
    assert!(!is_free());

    // A child that outlives the ledger does not keep the lease alive.
    drop(ours);
    assert!(is_free());
    end(child);

    // While another process has the whole ledger, everyone waits.
    let busy = holder(&root.path().join("ledger.lock"));
    let waiting = ledger(root.path());
    let swept = std::thread::spawn(move || waiting.take_over_dead(|_| true).unwrap().len());
    end(busy);
    assert_eq!(swept.join().unwrap(), 1);
}
