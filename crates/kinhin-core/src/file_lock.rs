//! Locks between processes, on a file. On macOS and Linux they are `flock` locks, which the Swift engine sees too.

use std::fs::File;
use std::io;
use std::path::Path;

use crate::os::{OpenHow, Os};
use crate::private_file::PRIVATE_FILE_MODE;

/// What to do when someone else holds the lock.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IfHeld {
    /// Wait for it. This blocks the thread, so call it outside the async runtime.
    Wait,
    /// Fail with [`io::ErrorKind::WouldBlock`].
    Fail,
}

/// An exclusive lock on a file, held until this is dropped or the process ends.
#[derive(Debug)]
pub struct FileLock {
    /// Closing it releases the lock. It closes on `exec`: a child that outlives this process must not keep the lock.
    file: File,
}

impl FileLock {
    /// Opens `path`, creating it for the owner only, and locks it.
    ///
    /// # Errors
    ///
    /// When the file cannot be opened or locked, and with [`io::ErrorKind::WouldBlock`] when another holder has it and
    /// `if_held` says to fail.
    pub fn acquire(os: &dyn Os, path: &Path, if_held: IfHeld) -> io::Result<Self> {
        let file = os.open(
            path,
            OpenHow::OpenOrCreate {
                mode: PRIVATE_FILE_MODE,
            },
        )?;
        loop {
            let locked = match if_held {
                IfHeld::Wait => os.lock_exclusive(&file),
                IfHeld::Fail => os.try_lock_exclusive(&file),
            };
            match locked {
                Ok(()) => return Ok(Self { file }),
                Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
                Err(error) => return Err(error),
            }
        }
    }

    /// The locked file, to change its content without letting go of it. On Windows no one else can read it meanwhile.
    #[must_use]
    pub const fn file(&self) -> &File {
        &self.file
    }
}

/// Whether anyone holds a lock on the existing file at `path`. A file that cannot be opened reads as held, so nothing is
/// deleted on a guess.
#[must_use]
pub fn is_held(os: &dyn Os, path: &Path) -> bool {
    os.open(path, OpenHow::Read)
        .and_then(|file| os.try_lock_shared(&file))
        .is_err()
}
