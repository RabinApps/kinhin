//! The versions of recipes that this machine has seen. `RecipeHistory.swift`.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::{Load, MAX_BYTES, load};

use super::ProServer;

/// The newest version of each recipe that this machine has saved, shown or used. The next save names it as the one it
/// builds on, so that the service can tell a save that would undo somebody's change.
///
/// Every call waits for the disk.
#[derive(Clone)]
pub struct RecipeHistory {
    os: Arc<dyn Os>,
    clock: Arc<dyn Clock>,
    log: Log,
    file: PathBuf,
}

impl RecipeHistory {
    /// The history in the directory `state`.
    #[must_use]
    pub fn new(state: &Path, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        Self {
            os,
            clock,
            log,
            file: state.join("recipe-versions.json"),
        }
    }

    /// The newest version that was seen, or 0: a new recipe builds on that.
    #[must_use]
    pub fn last_seen(&self, name: &str, workspace: &str, server: &ProServer) -> u64 {
        let versions = self.read();
        versions.get(&key(name, workspace, server)).copied().unwrap_or(0)
    }

    /// Remembers that `version` was seen. An older one, looked at on purpose, does not undo that a newer one was.
    pub fn record(&self, version: u64, name: &str, workspace: &str, server: &ProServer) {
        let mut versions = self.read();
        let seen = versions.entry(key(name, workspace, server)).or_default();
        *seen = version.max(*seen);
        self.write(&versions);
    }

    /// Forgets a recipe that is gone.
    pub fn forget(&self, name: &str, workspace: &str, server: &ProServer) {
        let mut versions = self.read();
        versions.remove(&key(name, workspace, server));
        self.write(&versions);
    }

    fn read(&self) -> BTreeMap<String, u64> {
        let decode = |bytes: &[u8]| serde_json::from_slice(bytes);
        match load(&*self.os, &self.file, self.clock.wall(), MAX_BYTES, decode) {
            Load::Missing => BTreeMap::new(),
            Load::Loaded(versions) => versions,
            Load::Corrupt(corrupt) => {
                self.log.error("recipes", &corrupt.to_string());
                BTreeMap::new()
            }
        }
    }

    /// A lost record costs one message about a conflict, so a failure is only logged.
    fn write(&self, versions: &BTreeMap<String, u64>) {
        // Every map of numbers has a JSON form.
        let bytes = serde_json::to_vec(versions).unwrap_or_default();
        let folder = self.file.parent().unwrap_or(&self.file);
        let written = create_private_directory(&*self.os, folder)
            .and_then(|()| write_private_file(&*self.os, &bytes, &self.file));
        if let Err(error) = written {
            let text = format!("remembering which recipe versions were seen failed: {error}");
            self.log.warn("recipes", &text);
        }
    }
}

fn key(name: &str, workspace: &str, server: &ProServer) -> String {
    format!("{} {workspace} {}", server.origin(), name.to_lowercase())
}
