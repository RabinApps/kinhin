//! What a restart hands from the old daemon to the new one. `RestartHandoff` in `Daemon+Drain.swift`; the Swift command
//! writes the file.

use std::io::ErrorKind;
use std::path::Path;

use kinhin_core::Error;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::state_file::read_bounded;
use kinhin_schema::{ReferenceDate, Timestamp};
use serde::Deserialize;

/// How old it may be in seconds. The restart that an older one was written for never happened.
const LIFETIME: f64 = 300.0;
/// Far more than the two flags and the date take.
const MAX_BYTES: u64 = 64 * 1024;

/// How the user had left the fleet.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Handoff {
    pub(crate) paused: bool,
    pub(crate) stopped: bool,
    written_at: ReferenceDate,
}

impl Handoff {
    /// Reads and removes the one in `support`, so that it counts once. An old or unreadable one counts as none.
    pub(crate) fn take(os: &dyn Os, support: &Path, now: Timestamp, log: &Log) -> Option<Self> {
        let file = support.join("restart-handoff.json");
        let read = match read_bounded(os, &file, MAX_BYTES) {
            Err(Error::Os(error)) if error.kind() == ErrorKind::NotFound => return None,
            Ok(bytes) => serde_json::from_slice::<Self>(&bytes).map_err(|error| error.to_string()),
            Err(error) => Err(error.to_string()),
        };
        if let Err(error) = os.remove_file(&file) {
            log.warn("daemon", &format!("could not remove the restart handoff: {error}"));
        }
        match read {
            Ok(handoff) => (now.seconds_since(handoff.written_at.timestamp()) < LIFETIME).then_some(handoff),
            Err(why) => {
                log.warn("daemon", &format!("ignoring an unreadable restart handoff: {why}"));
                None
            }
        }
    }
}
