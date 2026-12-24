//! Reading kinhin's own state files. A missing file means "no state". A file that cannot be read or decoded is moved aside
//! to `<name>.corrupt-<UTC time>` before the caller starts empty, so the next save cannot overwrite the evidence.

use std::fmt;
use std::fs::File;
use std::io::{self, Read};
use std::path::{Path, PathBuf};
use std::time::SystemTime;

use crate::os::{FileKind, OpenHow, Os};
use crate::timestamp::compact_utc;
use crate::{Error, Warning};

/// The most a state file may hold. The largest honest one is well under a megabyte; the limit only stops a planted or
/// runaway file from using all memory at startup.
pub const MAX_BYTES: u64 = 64 * 1024 * 1024;

/// What was found at the path of a state file. `E` is the decoder's error.
#[derive(Debug)]
pub enum Load<T, E> {
    /// No file: nothing was ever saved, or it was cleared.
    Missing,
    /// The decoded content.
    Loaded(T),
    /// The file was unreadable and is set aside. The caller starts empty and logs this as an error.
    Corrupt(Corrupt<E>),
}

/// An unreadable state file. Its `Display` is the line to log.
#[derive(Debug)]
pub struct Corrupt<E> {
    /// Where the file was.
    pub file: PathBuf,
    /// Where its content is now: the copy set aside, or `file` when the move failed.
    pub kept_at: PathBuf,
    /// Why it could not be used.
    pub reason: Unreadable<E>,
    /// Set when the file could not be moved. The caller logs it.
    pub not_moved: Option<Warning>,
}

impl<E: fmt::Display> fmt::Display for Corrupt<E> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "could not read {} ({}); starting empty, unreadable copy kept at {}",
            self.file.display(),
            self.reason,
            self.kept_at.display()
        )
    }
}

/// Why a state file could not be used.
#[derive(Debug, thiserror::Error)]
pub enum Unreadable<E> {
    /// Its bytes could not be read.
    #[error(transparent)]
    Read(Error),
    /// Its bytes are not what the decoder expects.
    #[error("{0}")]
    Decode(E),
}

/// Reads the state file at `file` with `decode`, and sets it aside when that fails. `now` names the copy.
pub fn load<T, E>(
    os: &dyn Os,
    file: &Path,
    now: SystemTime,
    max_bytes: u64,
    decode: impl FnOnce(&[u8]) -> Result<T, E>,
) -> Load<T, E> {
    // Not through a link: one that leads nowhere still exists and is set aside, not mistaken for no state.
    if os.symlink_metadata(file).is_err() {
        return Load::Missing;
    }
    let decoded = read_bounded(os, file, max_bytes)
        .map_err(Unreadable::Read)
        .and_then(|bytes| decode(&bytes).map_err(Unreadable::Decode));
    let reason = match decoded {
        Ok(value) => return Load::Loaded(value),
        Err(reason) => reason,
    };
    let (kept_at, not_moved) = match set_aside(os, file, now) {
        Ok(target) => (target, None),
        Err(warning) => (file.to_path_buf(), Some(warning)),
    };
    Load::Corrupt(Corrupt {
        file: file.to_path_buf(),
        kept_at,
        reason,
        not_moved,
    })
}

/// The bytes of `file`, at most `max_bytes`.
///
/// # Errors
///
/// When the file cannot be read, is not a regular file (a FIFO would block for ever, a device never ends) or holds more
/// than `max_bytes`, whatever size it claims.
pub fn read_bounded(os: &dyn Os, file: &Path, max_bytes: u64) -> Result<Vec<u8>, Error> {
    let handle = os.open(file, OpenHow::ReadNonBlocking)?;
    let info = os.file_metadata(&handle)?;
    if info.kind != FileKind::Regular {
        return Err(Error::NotARegularFile);
    }
    if info.size > max_bytes {
        return Err(Error::TooLarge {
            size: info.size,
            limit: max_bytes,
        });
    }
    let mut bytes = Vec::new();
    // One byte more than allowed tells a file that grew from one that just fits.
    let mut reader = Reader { os, file: &handle }.take(max_bytes.saturating_add(1));
    reader.read_to_end(&mut bytes)?;
    if reader.limit() == 0 {
        return Err(Error::GrewPastLimit { limit: max_bytes });
    }
    Ok(bytes)
}

struct Reader<'a> {
    os: &'a dyn Os,
    file: &'a File,
}

impl Read for Reader<'_> {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        self.os.read(self.file, buffer)
    }
}

/// Moves `file` to a free `<name>.corrupt-<UTC time>` next to it, or `-2`, `-3` and so on after that when the name is
/// taken, and returns the new path.
///
/// # Errors
///
/// When the move fails. The file is then still at its path.
pub fn set_aside(os: &dyn Os, file: &Path, now: SystemTime) -> Result<PathBuf, Warning> {
    let mut base = file.file_name().unwrap_or_default().to_os_string();
    base.push(format!(".corrupt-{}", compact_utc(now)));
    let mut target = file.with_file_name(&base);
    let mut suffix = 2_u64;
    while os.symlink_metadata(&target).is_ok() {
        let mut name = base.clone();
        name.push(format!("-{suffix}"));
        target = file.with_file_name(name);
        suffix += 1;
    }
    match os.rename(file, &target) {
        Ok(()) => Ok(target),
        Err(error) => Err(Warning {
            what: format!("moving unreadable {} aside", file.display()),
            error: Error::Os(error),
        }),
    }
}
