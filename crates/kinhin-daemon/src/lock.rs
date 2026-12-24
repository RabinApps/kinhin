//! The lock that lets one daemon run per support directory. Ported from `DaemonLock.swift`.

use std::fs::{File, OpenOptions};
use std::io;
use std::path::Path;

use kinhin_core::os::Os;
#[cfg(unix)]
use kinhin_core::private_file::PRIVATE_FILE_MODE;
use kinhin_core::private_file::create_private_directory;

use crate::Error;

/// The lock on `daemon.lock`, held until this is dropped or the process ends, so there is no stale lock to clean up.
///
/// It is the `flock` that the Swift daemon takes, so the two exclude each other. Asking whether a daemon answers cannot
/// replace it: two daemons that start together both find nobody. Every process that runs an engine takes it once and
/// holds it for as long as it runs one, also while it replaces that engine by another.
#[derive(Debug)]
pub struct DaemonLock {
    /// Closing it releases the lock. It closes on `exec`: a child that outlives the daemon must not keep the lock.
    _file: File,
}

impl DaemonLock {
    /// Takes the lock on `path`, creating the file and its directory for the owner only.
    ///
    /// # Errors
    ///
    /// [`Error::AlreadyRunning`] when someone else holds it, and [`Error::LockFailed`] when the file cannot be used, such
    /// as one that is a symbolic link.
    pub fn acquire(os: &dyn Os, path: &Path) -> Result<Self, Error> {
        let failed = |source| Error::LockFailed {
            path: path.to_path_buf(),
            source,
        };
        create_private_directory(os, path.parent().unwrap_or(path)).map_err(failed)?;
        let file = open(path).map_err(|error| failed(error.into()))?;
        os.try_lock_exclusive(&file).map_err(|error| match error.kind() {
            io::ErrorKind::WouldBlock => Error::AlreadyRunning,
            _ => failed(error.into()),
        })?;
        // The process id is only there for a person who looks; the lock is what counts, so a failure does no harm.
        let id = format!("{}\n", std::process::id());
        os.truncate(&file, 0)
            .and_then(|()| os.write_at(&file, id.as_bytes(), 0))
            .ok();
        Ok(Self { _file: file })
    }
}

/// Opens the file without following a symbolic link, so that writing the process id cannot cut off some other file.
fn open(path: &Path) -> io::Result<File> {
    let mut options = OpenOptions::new();
    options.read(true).write(true).create(true).truncate(false);
    owner_only_and_no_link(&mut options);
    options.open(path)
}

#[cfg(unix)]
fn owner_only_and_no_link(options: &mut OpenOptions) {
    use std::os::unix::fs::OpenOptionsExt;

    options
        .mode(PRIVATE_FILE_MODE)
        .custom_flags(rustix::fs::OFlags::NOFOLLOW.bits().cast_signed());
}

/// Opens a link itself instead of what it leads to. Who may use the file follows from its folder.
#[cfg(windows)]
fn owner_only_and_no_link(options: &mut OpenOptions) {
    use std::os::windows::fs::OpenOptionsExt;

    const FILE_FLAG_OPEN_REPARSE_POINT: u32 = 0x0020_0000;
    options.custom_flags(FILE_FLAG_OPEN_REPARSE_POINT);
}
