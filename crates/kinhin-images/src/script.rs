//! The user's own script, which runs last in a new image.

use std::path::{Path, PathBuf};

use kinhin_core::os::Os;
use kinhin_core::state_file::read_bounded;

use crate::ImageError;

/// Far more than anyone writes by hand.
const MAX_BYTES: u64 = 4 << 20;

/// A script that was read, before anything slow starts.
pub(crate) struct ProvisionScript {
    pub(crate) path: PathBuf,
    pub(crate) text: Vec<u8>,
}

impl ProvisionScript {
    /// The script at `path`, where `~` is `home`.
    pub(crate) fn read(os: &dyn Os, path: &str, home: &Path) -> Result<Self, ImageError> {
        let trimmed = path.trim();
        let place = match trimmed.strip_prefix('~') {
            Some("") => home.to_path_buf(),
            Some(rest) if rest.starts_with('/') => home.join(rest.trim_start_matches('/')),
            _ => PathBuf::from(trimmed),
        };
        let unusable = |why: String| ImageError::ProvisionScript {
            path: place.display().to_string(),
            why,
        };
        // Someone who writes `--provision-script ""` does not ask for the script in the config to be left out.
        if trimmed.is_empty() {
            return Err(unusable("path is empty".to_owned()));
        }
        let text = read_bounded(os, &place, MAX_BYTES).map_err(|error| unusable(error.to_string()))?;
        if text.trim_ascii().is_empty() {
            return Err(unusable("script is empty".to_owned()));
        }
        Ok(Self { path: place, text })
    }
}
