//! A log file that cannot grow without limit. Ported from `RotatingLogFile.swift`.

use std::fs::{File, OpenOptions};
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::Error;
use crate::os::{FileKind, Os};
use crate::private_file::PRIVATE_FILE_MODE;

#[cfg_attr(unix, path = "rotating_file/unix.rs")]
#[cfg_attr(windows, path = "rotating_file/windows.rs")]
mod platform;

/// A file that is only appended to and rotates by size: when a write would push it past its limit, `kinhin.log` becomes
/// `kinhin.log.1`, the previous `.1` becomes `.2`, and so on. The oldest is dropped.
///
/// Two processes may append to one file, but each counts only its own bytes and rotates by itself.
pub struct RotatingLogFile {
    os: Arc<dyn Os>,
    path: PathBuf,
    max_bytes: u64,
    keep: u32,
    /// `None` after a rotation, until the next line opens the file again.
    live: Option<Live>,
}

struct Live {
    file: File,
    size: u64,
}

impl RotatingLogFile {
    /// The size at which a log rotates, unless its owner says otherwise.
    pub const DEFAULT_MAX_BYTES: u64 = 5 * 1024 * 1024;
    /// How many older files are kept, unless the owner of the log says otherwise.
    pub const DEFAULT_KEEP: u32 = 3;

    /// Opens the log at `path` for its owner only, creating it when it is missing. It rotates before it holds more than
    /// `max_bytes`, and `keep` older files are kept, at least one.
    ///
    /// # Errors
    ///
    /// When the machine refuses to open the file, or something else stands at `path`, such as a symbolic link.
    pub fn open(os: Arc<dyn Os>, path: PathBuf, max_bytes: u64, keep: u32) -> Result<Self, Error> {
        let live = open_live(os.as_ref(), &path)?;
        Ok(Self {
            os,
            path,
            max_bytes,
            keep: keep.max(1),
            live: Some(live),
        })
    }

    /// Writes `data`, a whole line, at the end, rotating first when it no longer fits. A line that is longer than the limit
    /// is still written, to a file of its own. A rotation that fails loses older lines, never this one.
    ///
    /// # Errors
    ///
    /// When the file cannot be opened again after a rotation, or the machine refuses the write; the start of the line can
    /// then be in the file. The next call tries again.
    pub fn append(&mut self, data: &[u8]) -> Result<(), Error> {
        let added = u64::try_from(data.len()).unwrap_or(u64::MAX);
        let max_bytes = self.max_bytes;
        let full = self
            .live
            .take_if(|live| live.size > 0 && live.size.saturating_add(added) > max_bytes);
        if let Some(full) = full {
            self.live = self.rotated(full);
        }
        let live = match self.live {
            Some(ref mut live) => live,
            None => self.live.insert(open_live(self.os.as_ref(), &self.path)?),
        };
        write_all(self.os.as_ref(), &live.file, data)?;
        live.size = live.size.saturating_add(added);
        Ok(())
    }

    /// Moves `full` out of the way. Returns it, emptied, when it could not be moved, so that logging goes on and the limit
    /// still holds.
    fn rotated(&self, mut full: Live) -> Option<Live> {
        if self.shift().is_ok() {
            return None;
        }
        if platform::empty(self.os.as_ref(), &full.file, &self.path).is_ok() {
            full.size = 0;
        }
        Some(full)
    }

    /// Drops the oldest file and renames each of the others to the next number, the live one last.
    fn shift(&self) -> io::Result<()> {
        unless_missing(self.os.remove_file(&self.older(self.keep)))?;
        for number in (1..self.keep).rev() {
            unless_missing(self.os.rename(&self.older(number), &self.older(number + 1)))?;
        }
        self.os.rename(&self.path, &self.older(1))
    }

    fn older(&self, number: u32) -> PathBuf {
        let mut path = self.path.clone().into_os_string();
        path.push(format!(".{number}"));
        path.into()
    }
}

/// Every write lands at the end of the file, also when another process writes to it (the CLI and the daemon share one).
fn open_live(os: &dyn Os, path: &Path) -> Result<Live, Error> {
    let file = platform::protected(OpenOptions::new().append(true).create(true)).open(path)?;
    let info = os.file_metadata(&file)?;
    if info.kind != FileKind::Regular {
        return Err(Error::NotARegularFile);
    }
    // An older build left logs that everyone can read.
    os.set_file_mode(&file, PRIVATE_FILE_MODE)?;
    Ok(Live { file, size: info.size })
}

fn unless_missing(result: io::Result<()>) -> io::Result<()> {
    match result {
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        result => result,
    }
}

fn write_all(os: &dyn Os, file: &File, mut data: &[u8]) -> io::Result<()> {
    while !data.is_empty() {
        match os.write(file, data) {
            Ok(0) => return Err(io::ErrorKind::WriteZero.into()),
            Ok(written) => data = data.get(written..).unwrap_or_default(),
            Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
            Err(error) => return Err(error),
        }
    }
    Ok(())
}
