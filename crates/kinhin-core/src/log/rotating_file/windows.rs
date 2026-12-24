//! How a live log file is opened and emptied on Windows. The standard library opens every file so that it can be renamed
//! while it is open, which a rotation needs.

use std::fs::{File, OpenOptions};
use std::io;
use std::os::windows::fs::OpenOptionsExt;
use std::path::Path;

use crate::os::{OpenHow, Os};
use crate::private_file::PRIVATE_FILE_MODE;

const FILE_FLAG_OPEN_REPARSE_POINT: u32 = 0x0020_0000;

/// Opens a symbolic link planted at the path itself, not what it leads to. The caller then sees that it is no regular
/// file.
pub(super) fn protected(options: &mut OpenOptions) -> &mut OpenOptions {
    options.custom_flags(FILE_FLAG_OPEN_REPARSE_POINT)
}

/// Through a second handle: one that can only append may not cut a file.
pub(super) fn empty(os: &dyn Os, _live: &File, path: &Path) -> io::Result<()> {
    os.open(
        path,
        OpenHow::OpenOrCreate {
            mode: PRIVATE_FILE_MODE,
        },
    )
    .and_then(|file| os.truncate(&file, 0))
}
