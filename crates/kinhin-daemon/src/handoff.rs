//! What a restart hands from the old daemon to the new one. `RestartHandoff` in `Daemon+Drain.swift`. Either command writes
//! the file, and either daemon reads it.

use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use kinhin_core::Error;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_schema::{DateError, ReferenceDate, Timestamp};
use serde::{Deserialize, Serialize};

/// How old it may be in seconds. The restart that an older one was written for never happened.
const LIFETIME: f64 = 300.0;
/// Far more than the two flags and the date take.
const MAX_BYTES: u64 = 64 * 1024;

/// How the user had left the fleet.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Handoff {
    pub(crate) paused: bool,
    pub(crate) stopped: bool,
    written_at: ReferenceDate,
}

/// Why nothing is handed over.
#[derive(Debug, thiserror::Error)]
pub enum HandoffError {
    /// The clock shows a date that cannot be written.
    #[error(transparent)]
    Date(#[from] DateError),
    /// The file cannot be written.
    #[error(transparent)]
    File(#[from] Error),
}

fn file(support: &Path) -> PathBuf {
    support.join("restart-handoff.json")
}

impl Handoff {
    pub(crate) fn new(paused: bool, stopped: bool, now: Timestamp) -> Self {
        Self {
            paused,
            stopped,
            written_at: now.into(),
        }
    }

    /// Leaves it in `support` for the daemon that starts next.
    pub(crate) fn write(&self, os: &dyn Os, support: &Path) -> Result<(), Error> {
        // Two flags and a date always have a JSON form.
        let document = serde_json::to_vec(self).unwrap_or_default();
        write_private_file(os, &document, &file(support))
    }

    /// Takes back the one in `support`, if there is one.
    pub(crate) fn remove(os: &dyn Os, support: &Path, log: &Log) {
        match os.remove_file(&file(support)) {
            Err(error) if error.kind() != ErrorKind::NotFound => {
                log.warn("daemon", &format!("could not remove the restart handoff: {error}"));
            }
            _ => {}
        }
    }

    /// Reads and removes the one in `support`, so that it counts once. An old or unreadable one counts as none.
    pub(crate) fn take(os: &dyn Os, support: &Path, now: Timestamp, log: &Log) -> Option<Self> {
        let handoff = Self::take_any(os, support, log)?;
        (now.seconds_since(handoff.written_at.timestamp()) < LIFETIME).then_some(handoff)
    }

    /// Gives the one in `support` the date `now`, after work that may have taken longer than it lasts.
    pub(crate) fn renew(os: &dyn Os, support: &Path, now: Timestamp, log: &Log) -> Result<(), Error> {
        Self::take_any(os, support, log)
            .map_or(Ok(()), |old| Self::new(old.paused, old.stopped, now).write(os, support))
    }

    /// Reads and removes the one in `support`, however old it is.
    fn take_any(os: &dyn Os, support: &Path, log: &Log) -> Option<Self> {
        let read = match read_bounded(os, &file(support), MAX_BYTES) {
            Err(Error::Os(error)) if error.kind() == ErrorKind::NotFound => return None,
            Ok(bytes) => serde_json::from_slice::<Self>(&bytes).map_err(|error| error.to_string()),
            Err(error) => Err(error.to_string()),
        };
        Self::remove(os, support, log);
        match read {
            Ok(handoff) => Some(handoff),
            Err(why) => {
                log.warn("daemon", &format!("ignoring an unreadable restart handoff: {why}"));
                None
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The sample that a Swift test writes and reads as well.
    #[test]
    fn the_form_is_the_one_of_swift() {
        let sample = include_str!("../../../Tests/Fixtures/state/restart-handoff.json");
        let handoff: Handoff = serde_json::from_str(sample).unwrap();
        let written_at = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        assert_eq!(handoff, Handoff::new(true, false, written_at));
        let written = serde_json::to_string(&handoff).unwrap();
        assert_eq!(serde_json::from_str::<Handoff>(&written).unwrap(), handoff);
    }
}
