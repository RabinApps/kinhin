//! The records of the instances, in memory and in `fleet.json`. Ported from `FleetStore.swift`; both engines read each
//! other's file (`docs/state-format.md`, section 4).

use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use kinhin_core::Error;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::{Load, MAX_BYTES, load};
use kinhin_domain::{VmRecord, counted};

use crate::lock::lock;
use crate::now::Now;

/// An unreadable `fleet.json` that was moved out of the way: the fleet started without its records.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct SetAside {
    /// Where its content is now.
    pub(crate) kept_at: PathBuf,
}

/// Every record of the fleet.
///
/// | Lock | Held | Order |
/// |---|---|---|
/// | `writing` | while the records are copied and written to disk | before `records` and `failure` |
/// | `records` | to copy records in or out | leaf |
/// | `failure` | to copy the text in or out | leaf |
///
/// `writing` makes the last write the newest one. No lock is held across an await.
pub(crate) struct Store {
    os: Arc<dyn Os>,
    now: Now,
    log: Log,
    file: PathBuf,
    writing: Mutex<()>,
    records: Mutex<Vec<VmRecord>>,
    /// Why the file does not have the newest records.
    failure: Mutex<Option<String>>,
}

impl SetAside {
    /// The alert about it.
    pub(crate) fn message(&self) -> String {
        format!(
            "fleet.json was unreadable, so kinhin started without its VM records (job and repo attribution is lost); the \
             unreadable file is kept at {}",
            self.kept_at.display()
        )
    }
}

impl Store {
    /// Reads `file`. A missing one is an empty fleet.
    pub(crate) fn open(os: Arc<dyn Os>, now: Now, log: Log, file: PathBuf) -> (Self, Option<SetAside>) {
        let store = Self {
            os,
            now,
            log,
            file,
            writing: Mutex::default(),
            records: Mutex::default(),
            failure: Mutex::default(),
        };
        let set_aside = store.reload();
        (store, set_aside)
    }

    /// Reads the file again. Without a good one, the records in memory stay.
    pub(crate) fn reload(&self) -> Option<SetAside> {
        let decode = |bytes: &[u8]| serde_json::from_slice::<Vec<VmRecord>>(bytes);
        match load(&*self.os, &self.file, self.now.clock().wall(), MAX_BYTES, decode) {
            Load::Missing => None,
            Load::Loaded(records) => {
                *lock(&self.records) = records;
                None
            }
            Load::Corrupt(corrupt) => {
                if let Some(warning) = &corrupt.not_moved {
                    self.log.warn("engine", &warning.to_string());
                }
                self.log.error("engine", &corrupt.to_string());
                Some(SetAside {
                    kept_at: corrupt.kept_at,
                })
            }
        }
    }

    /// Every record, in the order they were made.
    pub(crate) fn all(&self) -> Vec<VmRecord> {
        lock(&self.records).clone()
    }

    /// The record of `id`.
    pub(crate) fn get(&self, id: &str) -> Option<VmRecord> {
        lock(&self.records).iter().find(|record| record.id == id).cloned()
    }

    /// Adds `record`, or puts it in the place of the one with its id.
    pub(crate) fn upsert(&self, record: VmRecord) {
        {
            let mut records = lock(&self.records);
            match records.iter_mut().find(|other| other.id == record.id) {
                Some(place) => *place = record,
                None => records.push(record),
            }
        }
        self.persist();
    }

    /// Changes the record of `id`. One that was removed does not come back, and a change that changes nothing is neither
    /// dated nor written. Returns whether something changed.
    pub(crate) fn update(&self, id: &str, change: impl FnOnce(&mut VmRecord)) -> bool {
        let is_changed = lock(&self.records)
            .iter_mut()
            .find(|record| record.id == id)
            .is_some_and(|record| {
                let before = record.clone();
                change(record);
                let is_changed = *record != before;
                if is_changed {
                    record.updated_at = self.now.get().into();
                }
                is_changed
            });
        if is_changed {
            self.persist();
        }
        is_changed
    }

    /// Removes the record of `id`.
    pub(crate) fn remove(&self, id: &str) {
        lock(&self.records).retain(|record| record.id != id);
        self.persist();
    }

    /// Replaces all records.
    pub(crate) fn replace_all(&self, records: Vec<VmRecord>) {
        *lock(&self.records) = records;
        self.persist();
    }

    /// Why the file does not have the newest records; `None` when it has them.
    pub(crate) fn failure(&self) -> Option<String> {
        lock(&self.failure).clone()
    }

    /// Writes the records. A failure is logged and kept for the status: the fleet goes on with those in memory.
    fn persist(&self) {
        let _writing = lock(&self.writing);
        let records = self.all();
        let written = serde_json::to_vec(&records)
            .map_err(std::io::Error::from)
            .map_err(Error::from)
            .and_then(|data| write_private_file(&*self.os, &data, &self.file));
        let failure = written.err().map(|error| {
            let records = counted(records.len(), "VM record", "VM records");
            format!("persisting {records} failed: {error}")
        });
        if let Some(failure) = &failure {
            self.log.error("engine", failure);
        }
        *lock(&self.failure) = failure;
    }
}

#[cfg(test)]
mod tests;
