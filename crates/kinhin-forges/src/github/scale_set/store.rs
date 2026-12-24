//! Remembers on disk which session a scale set has, so that the next start can go on with it after a crash. GitHub allows
//! one session for each scale set and refuses another until the first is deleted or has timed out. Ported from
//! `ScaleSetSessionStore.swift`; both engines read each other's file (`docs/state-format.md`).

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::Error;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::{Load, load};
use kinhin_domain::Timestamp;
use serde::{Deserialize, Serialize};

use crate::http::Services;

/// The most bytes such a file may have. An honest one has some hundred.
const MAX_BYTES: u64 = 16 * 1024;

/// The file of one scale set.
#[derive(Clone)]
pub(super) struct SessionStore {
    os: Arc<dyn Os>,
    services: Services,
    file: PathBuf,
}

/// The session, as Swift writes it.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Record {
    pub(super) scale_set_id: i64,
    pub(super) session_id: String,
    pub(super) owner_name: String,
    created_at: String,
}

impl SessionStore {
    /// The file for the scale set `set` of `account` in `folder`.
    pub(super) fn new(os: Arc<dyn Os>, services: Services, folder: &Path, account: &str, set: &str) -> Self {
        let safe = |text: &str| {
            let is_safe = |c: char| c.is_alphanumeric() || "-_.".contains(c);
            text.replace(|c| !is_safe(c), "_")
        };
        let name = format!("scaleset-session-{}-{}.json", safe(account), safe(set));
        Self {
            os,
            services,
            file: folder.join(name),
        }
    }

    /// The session that was open last, if it was not deleted.
    pub(super) fn load(&self) -> Option<Record> {
        let decode = |bytes: &[u8]| serde_json::from_slice(bytes);
        match load(&*self.os, &self.file, self.services.clock.wall(), MAX_BYTES, decode) {
            Load::Loaded(record) => Some(record),
            Load::Missing => None,
            Load::Corrupt(corrupt) => {
                self.services.log.error("scaleset", &corrupt.to_string());
                None
            }
        }
    }

    pub(super) fn save(&self, scale_set_id: i64, session_id: String, owner_name: String) {
        let record = Record {
            scale_set_id,
            session_id,
            owner_name,
            created_at: self.services.now().map(Timestamp::to_iso8601).unwrap_or_default(),
        };
        if let Err(error) = self.write(&record) {
            let text = format!("could not record the session for crash recovery: {error}");
            self.services.log.warn("scaleset", &text);
        }
    }

    fn write(&self, record: &Record) -> Result<(), Error> {
        create_private_directory(&*self.os, self.file.parent().unwrap_or(&self.file))?;
        // A struct of numbers and texts is always JSON.
        let json = serde_json::to_vec(record).unwrap_or_default();
        write_private_file(&*self.os, &json, &self.file)
    }

    /// Forgets the session.
    pub(super) fn clear(&self) {
        if self.os.symlink_metadata(&self.file).is_err() {
            return;
        }
        if let Err(error) = self.os.remove_file(&self.file) {
            let text = format!("clearing the recorded session {}: {error}", self.file.display());
            self.services.log.warn("scaleset", &text);
        }
    }
}
