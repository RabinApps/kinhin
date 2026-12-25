//! Which kinhin processes own which instances. Ported from `InstanceLedger.swift`; a Swift and a Rust process share it.
//!
//! Each instance has one file, which its owner keeps locked (`flock`). The kernel drops the lock when the process dies,
//! however it dies, so "locked" is exactly "the owner is alive": no process ids, which are used again, and no heartbeats.
//!
//! ```text
//! <state>/instances/ledger.lock           held for the length of one read and write of the files below
//! <state>/instances/leases/<name>.json    one instance; locked while its owner lives
//! <state>/instances/waiting/<name>.json   one place in line; locked while its owner waits
//! ```
//!
//! A file that nobody has locked is what a dead process left: the record of an instance kinhin created and may still have
//! to delete. kinhin deletes only instances it has such a record for.
//!
//! On Windows, where no one can read a file that is locked, the lock is on a `<name>.lock` next to it.

mod admission;
mod error;
mod files;

pub use admission::{
    Blockage, FLEET_TICKET_PREFIX, MAC_OS_VM_LIMIT, Occupant, SlotLimits, TASK_INSTANCE_PREFIX, Ticket,
};
pub use error::LedgerError;

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_domain::{RuntimeId, Timestamp};
use serde::{Deserialize, Serialize};

use files::{Files, Folder, LockPlace, Record, Records, epoch_millis};

/// The record of one instance.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Lease {
    /// The name of the instance: letters, digits, `.`, `_` and `-`, and no `.` at the start.
    pub name: String,
    /// What it runs on.
    pub runtime: RuntimeId,
    /// Whether it is a macOS VM, which counts against Apple's limit.
    #[serde(rename = "isMacOS")]
    pub is_mac_os: bool,
    /// When it was asked for.
    #[serde(with = "epoch_millis")]
    pub since: Timestamp,
}

impl Record for Lease {
    const FOLDER: Folder = Folder::Leases;

    fn name(&self) -> &str {
        &self.name
    }
}

/// The instances and the waiters of every kinhin process with one support directory.
///
/// Every method except [`InstanceLedger::held_names`] reads or writes files and may wait a moment for another process, so
/// call it outside the async runtime. Dropping the ledger lets go of all it holds and keeps the records, as the end of
/// the process does.
pub struct InstanceLedger {
    files: Files,
}

impl InstanceLedger {
    /// The ledger in `directory`, which is `instances` in the state directory. Creates nothing yet.
    #[must_use]
    pub fn new(directory: PathBuf, os: Arc<dyn Os>, log: Log) -> Self {
        Self {
            files: Files::new(directory, os, log, LockPlace::CURRENT),
        }
    }

    /// Records `lease` as this process's, replacing what it already held under that name.
    ///
    /// # Errors
    /// When another process that is alive has the name, or the record cannot be written. In the second case the name counts
    /// as held, without a record others can read, until [`InstanceLedger::release`].
    pub fn hold(&self, lease: &Lease) -> Result<(), LedgerError> {
        self.files.exclusive(|| self.files.write(lease))
    }

    /// Lets go of the instance `name` and removes its record: the instance is gone. Does nothing for a name that this
    /// process does not hold. A record that cannot be removed is logged, and reads as one of a dead process.
    pub fn release(&self, name: &str) {
        let Some(held) = self.files.take(Folder::Leases, name) else {
            return;
        };
        let what = format!("removing the lease of {name}");
        self.files
            .best_effort(&what, || self.files.remove(Folder::Leases, name));
        // Only now: a record that is free and still there reads as one of a dead process.
        drop(held);
    }

    /// Lets go of the instance `name` and keeps its record, so that a later sweep tries again: for an instance that may
    /// still exist.
    pub fn release_keeping_record(&self, name: &str) {
        drop(self.files.take(Folder::Leases, name));
    }

    /// The instances whose owner is alive, this process included, by name.
    ///
    /// # Errors
    /// When the records cannot be read.
    pub fn live(&self) -> Result<Vec<Lease>, LedgerError> {
        self.files.exclusive(|| self.leases()).map(|leases| leases.live)
    }

    /// Every instance there is a record of, those of dead processes included, by name.
    ///
    /// # Errors
    /// When the records cannot be read.
    pub fn recorded(&self) -> Result<Vec<Lease>, LedgerError> {
        let leases = self.files.exclusive(|| self.leases())?;
        let mut all = leases.live;
        all.extend(leases.dead);
        all.sort_by(|a, b| a.name.cmp(&b.name));
        Ok(all)
    }

    /// Takes over every record of a dead process that `matching` accepts, so that only this caller acts on it. The caller
    /// must release each of them.
    ///
    /// # Errors
    /// When the records cannot be read, or one cannot be taken over. Those taken before that one stay held.
    pub fn take_over_dead(&self, matching: impl Fn(&Lease) -> bool) -> Result<Vec<Lease>, LedgerError> {
        self.files.exclusive(|| {
            let mut dead = self.leases()?.dead;
            dead.retain(matching);
            dead.iter().try_for_each(|lease| self.files.write(lease))?;
            Ok(dead)
        })
    }

    /// The names of the instances that this process holds, in order.
    #[must_use]
    pub fn held_names(&self) -> Vec<String> {
        self.files.held_names(Folder::Leases)
    }

    /// Every record, by name. Only while the ledger is locked.
    fn leases(&self) -> Result<Records<Lease>, LedgerError> {
        let mut leases = self.files.read_all::<Lease>()?;
        leases.live.sort_by(|a, b| a.name.cmp(&b.name));
        leases.dead.sort_by(|a, b| a.name.cmp(&b.name));
        Ok(leases)
    }
}
