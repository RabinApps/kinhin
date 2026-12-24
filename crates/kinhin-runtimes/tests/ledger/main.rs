//! The instance ledger: `InstanceLedgerTests`, and the ledger's part of `StateFixtureTests` and `SharedSlotsEngineTests`,
//! in Swift. A second ledger on the same directory stands in for another process: `flock` conflicts between open files,
//! not only between processes.
#![cfg(test)]

mod admission;
mod faults;
mod leases;

use std::fs;
use std::io::{self, ErrorKind};
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeId, Timestamp};
use kinhin_runtimes::{Blockage, InstanceLedger, Lease, LedgerError, MAC_OS_VM_LIMIT, Occupant, SlotLimits};
use kinhin_testkit::os::FaultyOs;
use serde_json::Value;
use tempfile::{TempDir, tempdir};

/// A state directory, and what the ledgers on it log.
struct Bench {
    root: TempDir,
    log: Log,
}

impl Bench {
    fn new() -> Self {
        // The lines stay in memory, where the tests read them; nothing writes them out.
        let (log, _writer) = Log::new(
            LogOptions::default(),
            Arc::new(LogRedactor::new().unwrap()),
            Arc::new(SystemClock::new()),
            Box::new(io::sink()),
        );
        Self {
            root: tempdir().unwrap(),
            log,
        }
    }

    /// Another process.
    fn ledger(&self) -> InstanceLedger {
        InstanceLedger::new(self.directory(), Arc::new(SystemOs), self.log.clone())
    }

    /// Another process, on a machine that can fail.
    fn faulty(&self) -> (InstanceLedger, Arc<FaultyOs>) {
        let os = Arc::new(FaultyOs::new());
        (InstanceLedger::new(self.directory(), os.clone(), self.log.clone()), os)
    }

    fn directory(&self) -> PathBuf {
        self.root.path().join("instances")
    }

    fn lease(&self, name: &str) -> PathBuf {
        self.directory().join("leases").join(format!("{name}.json"))
    }

    fn ticket(&self, name: &str) -> PathBuf {
        self.directory().join("waiting").join(format!("{name}.json"))
    }

    fn logged(&self) -> Vec<String> {
        let entries = self.log.recent(usize::MAX);
        entries
            .iter()
            .map(|entry| format!("{}: {}", entry.component, entry.message))
            .collect()
    }
}

/// Puts a file there as a dead process would have left it.
fn plant(path: &Path, content: impl AsRef<[u8]>) {
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, content).unwrap();
    drop(owner_of(path));
}

/// Holds a record as its owner in another process does.
fn owner_of(path: &Path) -> FileLock {
    let locked = if cfg!(windows) {
        path.with_extension("lock")
    } else {
        path.to_path_buf()
    };
    FileLock::acquire(&SystemOs, &locked, IfHeld::Fail).unwrap()
}

/// A file that the Swift engine wrote.
fn fixture(name: &str) -> String {
    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state");
    fs::read_to_string(fixtures.join(name)).unwrap()
}

fn json(path: &Path) -> Value {
    serde_json::from_slice(&fs::read(path).unwrap()).unwrap()
}

fn at(second: u32) -> Timestamp {
    Timestamp::from_unix_seconds(1_000.0 + f64::from(second)).unwrap()
}

fn lease(name: &str) -> Lease {
    Lease {
        name: name.to_owned(),
        runtime: RuntimeId::Tart,
        is_mac_os: true,
        since: at(0),
    }
}

fn names(leases: &[Lease]) -> Vec<&str> {
    leases.iter().map(|lease| &*lease.name).collect()
}

const MAC_OS: SlotLimits = SlotLimits {
    total: 4,
    is_mac_os: true,
    total_only_with_tasks: false,
};

const LINUX: SlotLimits = SlotLimits {
    is_mac_os: false,
    ..MAC_OS
};

/// Asks for a slot for the task `name`, which queues when there is none.
fn admit(ledger: &InstanceLedger, name: &str, limits: SlotLimits, second: u32) -> Option<Blockage> {
    let lease = Lease {
        is_mac_os: limits.is_mac_os,
        since: at(second),
        ..lease(&format!("kinhintask-{name}"))
    };
    ledger.admit(&lease, limits, &[], Some(&lease.name)).unwrap()
}
