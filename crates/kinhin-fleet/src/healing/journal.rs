//! `healing.json`. Both engines read each other's file (`docs/state-format.md`).

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::{Load, MAX_BYTES, load};
use kinhin_plan::healing::{Event, Journal};

use crate::lock::lock;
use crate::now::Now;

/// The file of the journal. It is a history: losing it costs nothing but that, so a failure is only logged.
pub(super) struct File {
    os: Arc<dyn Os>,
    log: Log,
    path: PathBuf,
    now: Now,
    /// What was written last. Held during a write, so that the last one is the newest.
    written: Mutex<Option<Journal>>,
}

impl File {
    pub(super) fn new(os: Arc<dyn Os>, log: Log, directory: &Path, now: Now) -> Self {
        Self {
            os,
            log,
            path: directory.join("healing.json"),
            now,
            written: Mutex::default(),
        }
    }

    /// What an earlier engine wrote. A file that cannot be read is moved aside.
    pub(super) fn read(&self) -> Journal {
        *lock(&self.written) = None;
        let decode = |bytes: &[u8]| serde_json::from_slice::<Vec<Event>>(bytes);
        match load(&*self.os, &self.path, self.now.clock().wall(), MAX_BYTES, decode) {
            Load::Missing => {
                // An empty one need not be written.
                *lock(&self.written) = Some(Journal::default());
                Journal::default()
            }
            Load::Loaded(events) => Journal::left_behind(events, self.now.get()),
            Load::Corrupt(corrupt) => {
                self.log.error("healing", &corrupt.to_string());
                if let Some(warning) = &corrupt.not_moved {
                    self.log.warn("healing", &warning.to_string());
                }
                Journal::default()
            }
        }
    }

    /// Writes the journal as `newest` gives it then, unless the file has it already.
    pub(super) fn write(&self, newest: impl FnOnce() -> Journal) {
        let mut written = lock(&self.written);
        let newest = newest();
        if written.as_ref() == Some(&newest) {
            return;
        }
        // Everything in a journal has a JSON form.
        let bytes = serde_json::to_vec(&newest).unwrap_or_default();
        *written = match write_private_file(&*self.os, &bytes, &self.path) {
            Ok(()) => Some(newest),
            Err(error) => {
                let text = format!("could not save the healing journal: {error}");
                self.log.warn("healing", &text);
                None
            }
        };
    }
}
