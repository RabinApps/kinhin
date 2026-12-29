//! The private folder that an image is in while it moves. `RecipeImageFiles.swift`.

use std::path::{Path, PathBuf};
use std::process;
use std::sync::Arc;

use kinhin_core::host::has_process;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::create_private_directory;

use super::{ImageCarrier, RecipeImageError};
use crate::recipes::document::hexadecimal;

const PREFIX: &str = "image-transfer-";

/// It goes with everything in it when this is dropped.
pub(super) struct TransferFolder {
    pub(super) path: PathBuf,
    os: Arc<dyn Os>,
    log: Log,
}

impl ImageCarrier {
    /// Makes a new one, and removes those of processes that were killed and could not remove their gigabytes.
    pub(super) fn folder(&self) -> Result<TransferFolder, RecipeImageError> {
        let log = &self.tool.tool.services().log;
        for name in self.os.read_dir(&self.state).unwrap_or_default() {
            let owner = name
                .to_str()
                .and_then(|name| name.strip_prefix(PREFIX)?.split('-').next()?.parse().ok());
            if owner.is_some_and(|owner| !has_process(owner)) {
                remove(&*self.os, &self.state.join(name), log);
            }
        }
        let mut random = [0; 8];
        let named = self.os.random(&mut random).map_err(kinhin_core::Error::from);
        let path = self
            .state
            .join(format!("{PREFIX}{}-{}", process::id(), hexadecimal(&random)));
        let made = named.and_then(|()| create_private_directory(&*self.os, &path));
        made.map_err(|error| RecipeImageError::Disk(error.to_string()))?;
        Ok(TransferFolder {
            path,
            os: Arc::clone(&self.os),
            log: log.clone(),
        })
    }
}

impl Drop for TransferFolder {
    fn drop(&mut self) {
        remove(&*self.os, &self.path, &self.log);
    }
}

fn remove(os: &dyn Os, path: &Path, log: &Log) {
    if let Err(error) = os.remove_dir_all(path) {
        let text = format!("removing an image's temporary files failed: {error}");
        log.warn("recipes", &text);
    }
}
