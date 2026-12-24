//! How a live log file is opened and emptied on macOS and Linux.

use std::fs::{File, OpenOptions};
use std::io;
use std::os::unix::fs::OpenOptionsExt;
use std::path::Path;

use rustix::fs::OFlags;

use crate::os::Os;
use crate::private_file::PRIVATE_FILE_MODE;

/// Creates the file for its owner only, and refuses a symbolic link planted at its path.
pub(super) fn protected(options: &mut OpenOptions) -> &mut OpenOptions {
    options
        .mode(PRIVATE_FILE_MODE)
        .custom_flags(OFlags::NOFOLLOW.bits().cast_signed())
}

/// Cuts the open file itself, whatever is at its path by now.
pub(super) fn empty(os: &dyn Os, live: &File, _path: &Path) -> io::Result<()> {
    os.truncate(live, 0)
}
