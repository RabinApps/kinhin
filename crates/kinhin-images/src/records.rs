//! A file with what is known about some images. Both engines and the command write it, so it is read again before every
//! use.

use std::path::PathBuf;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::UNIX_EPOCH;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::{Load, MAX_BYTES, load};
use kinhin_domain::{Iso8601Date, Timestamp};
use serde::Serialize;
use serde::de::DeserializeOwned;
use tokio::task::spawn_blocking;

/// The records in one file.
pub(crate) struct Records<T> {
    parts: Arc<Parts>,
    /// Only the type of what is in the file.
    kind: std::marker::PhantomData<fn() -> T>,
}

struct Parts {
    os: Arc<dyn Os>,
    clock: Arc<dyn Clock>,
    log: Log,
    file: PathBuf,
    /// What one record is about, for the log.
    what: &'static str,
    /// Held from reading to writing, so that two changes in this process do not lose each other's record.
    turn: Mutex<()>,
}

impl<T> Clone for Records<T> {
    fn clone(&self) -> Self {
        Self {
            parts: Arc::clone(&self.parts),
            kind: self.kind,
        }
    }
}

impl<T: Serialize + DeserializeOwned + Send + 'static> Records<T> {
    pub(crate) fn new(file: PathBuf, what: &'static str, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        let turn = Mutex::default();
        let parts = Parts {
            os,
            clock,
            log,
            file,
            what,
            turn,
        };
        Self {
            parts: Arc::new(parts),
            kind: std::marker::PhantomData,
        }
    }

    /// All of them. A file that cannot be read is moved aside, and counts as empty.
    pub(crate) async fn all(&self) -> Vec<T> {
        self.blocking(Parts::read).await
    }

    /// Changes them. `change` gets the time as well; with a clock that is set to a year that no record can hold, nothing
    /// is changed.
    pub(crate) async fn change(&self, change: impl FnOnce(&mut Vec<T>, Iso8601Date) + Send + 'static) {
        self.blocking(move |parts| {
            let _turn = parts.turn.lock().unwrap_or_else(PoisonError::into_inner);
            let Some(now) = parts.now() else { return };
            let mut records = parts.read();
            change(&mut records, now);
            parts.write(&records);
        })
        .await;
    }

    /// Does `work`, which waits for the disk, where it holds up nothing else.
    async fn blocking<R: Default + Send + 'static>(&self, work: impl FnOnce(&Parts) -> R + Send + 'static) -> R {
        let parts = Arc::clone(&self.parts);
        // It fails only when the process ends.
        spawn_blocking(move || work(&parts)).await.unwrap_or_default()
    }
}

impl Parts {
    fn read<T: DeserializeOwned>(&self) -> Vec<T> {
        let decode = |bytes: &[u8]| serde_json::from_slice(bytes);
        match load(&*self.os, &self.file, self.clock.wall(), MAX_BYTES, decode) {
            Load::Missing => Vec::new(),
            Load::Loaded(records) => records,
            Load::Corrupt(corrupt) => {
                self.log.error("images", &corrupt.to_string());
                if let Some(warning) = &corrupt.not_moved {
                    self.log.warn("images", &warning.to_string());
                }
                Vec::new()
            }
        }
    }

    /// A record that is lost costs a baseline or another bake, so a failure is only logged.
    fn write<T: Serialize>(&self, records: &[T]) {
        // Everything in a record has a JSON form.
        let bytes = serde_json::to_vec(records).unwrap_or_default();
        // The first record can come before anything else has made the directory.
        let folder = self.file.parent().unwrap_or(&self.file);
        let written = create_private_directory(&*self.os, folder)
            .and_then(|()| write_private_file(&*self.os, &bytes, &self.file));
        if let Err(error) = written {
            let text = format!("persisting {} {} record(s) failed: {error}", records.len(), self.what);
            self.log.warn("images", &text);
        }
    }

    /// The time, unless the clock is set to a year that no record can hold.
    fn now(&self) -> Option<Iso8601Date> {
        let since_1970 = self.clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default();
        let now = Timestamp::from_unix_seconds(since_1970.as_secs_f64()).ok();
        now.map(Iso8601Date::from)
    }
}
