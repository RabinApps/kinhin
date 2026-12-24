//! `image_updates:`: following newer versions of the bases that images are made from.

use crate::error::Result;
use crate::value::{choose_listed, within};
use crate::written;

choice! {
    /// What to do when a prepared image has a newer base.
    pub enum ImageUpdateMode {
        /// Do not look.
        Off = "off",
        /// Say so.
        Notify = "notify",
        /// Prepare the image again once the user agrees.
        Approve = "approve",
        /// Prepare it again when nothing runs.
        Auto = "auto",
    }
}

/// `image_updates:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImageUpdates {
    /// `image_updates.mode`: for each image that does not say.
    pub mode: ImageUpdateMode,
    /// `image_updates.check_interval_hours`: hours between two looks.
    pub check_interval_hours: i64,
    /// `image_updates.quiet_minutes`: how long nothing has to run before an image is prepared on its own.
    pub quiet_minutes: i64,
}

impl Default for ImageUpdates {
    fn default() -> Self {
        Self {
            mode: ImageUpdateMode::Notify,
            check_interval_hours: 24,
            quiet_minutes: 10,
        }
    }
}

pub(crate) fn read(written: Option<&written::ImageUpdates>) -> Result<ImageUpdates> {
    let default = ImageUpdates::default();
    let Some(written) = written else { return Ok(default) };
    let mode = mode(written.mode.as_deref(), "image_updates.mode")?;
    let hours = written.check_interval_hours;
    let hours = within(hours, &(1..=168), "image_updates.check_interval_hours", "")?;
    let minutes = within(written.quiet_minutes, &(1..=1440), "image_updates.quiet_minutes", "")?;
    Ok(ImageUpdates {
        mode: mode.unwrap_or(default.mode),
        check_interval_hours: hours.unwrap_or(default.check_interval_hours),
        quiet_minutes: minutes.unwrap_or(default.quiet_minutes),
    })
}

/// A mode, which an image can also have for itself.
pub(crate) fn mode(raw: Option<&str>, key: &str) -> Result<Option<ImageUpdateMode>> {
    raw.map(|raw| choose_listed(raw, key)).transpose()
}
