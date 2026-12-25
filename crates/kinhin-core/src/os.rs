//! The machine calls that can fail. Everything else in this crate reaches the machine through [`Os`], so a test can make
//! any call fail and check what is left behind.

use std::ffi::OsString;
use std::fs::{self, File, Metadata, OpenOptions};
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};

use crate::runtime_guard;

#[cfg_attr(unix, path = "os/unix.rs")]
#[cfg_attr(windows, path = "os/windows.rs")]
mod platform;

/// How to open a file. Every handle closes on `exec`, so a child never inherits one.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OpenHow {
    /// Read an existing file.
    Read,
    /// Read an existing file, without waiting for a writer when it is a FIFO.
    ReadNonBlocking,
    /// Write a file that must not exist yet, not even as a symbolic link. The mode only applies on Unix.
    CreateNew {
        /// Permission bits, before the process umask.
        mode: u32,
    },
    /// Read and write a file, creating it when it is missing and keeping its content when it is not.
    OpenOrCreate {
        /// Permission bits of a file this creates, before the process umask.
        mode: u32,
    },
}

impl OpenHow {
    fn options(self) -> OpenOptions {
        let mut options = OpenOptions::new();
        match self {
            Self::Read => options.read(true),
            Self::ReadNonBlocking => platform::without_blocking(options.read(true)),
            Self::CreateNew { mode } => platform::with_mode(options.write(true).create_new(true), mode),
            Self::OpenOrCreate { mode } => {
                platform::with_mode(options.read(true).write(true).create(true).truncate(false), mode)
            }
        };
        options
    }
}

/// What kind of entry a path or a handle names.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FileKind {
    /// An ordinary file.
    Regular,
    /// A directory.
    Directory,
    /// A symbolic link. Only [`Os::symlink_metadata`] reports one.
    Symlink,
    /// A FIFO, a socket or a device. Never reported on Windows, which calls all of them files.
    Other,
}

/// What the machine says about a file.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FileInfo {
    /// What it is.
    pub kind: FileKind,
    /// Its size in bytes.
    pub size: u64,
    /// The user id of its owner; always 0 on Windows, which has none.
    pub owner: u32,
    /// The group id of its group; always 0 on Windows, which has none.
    pub group: u32,
    /// Its permission bits (`0o7777`); always 0 on Windows, which has none.
    pub mode: u32,
}

impl From<Metadata> for FileInfo {
    fn from(metadata: Metadata) -> Self {
        let kind = if metadata.is_dir() {
            FileKind::Directory
        } else if metadata.is_symlink() {
            FileKind::Symlink
        } else {
            platform::file_kind(&metadata)
        };
        Self {
            kind,
            size: metadata.len(),
            owner: platform::owner(&metadata),
            group: platform::group(&metadata),
            mode: platform::mode(&metadata),
        }
    }
}

/// Room on a file system, in bytes.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DiskSpace {
    /// What this user may still write.
    pub available: u64,
    /// What this user may still write once macOS has cleared by itself what it can, as it does for something important.
    /// 0 on a disk where macOS clears nothing. The same as `available` on other systems.
    pub after_cleanup: u64,
    /// The size of the file system.
    pub total: u64,
}

/// The volume that holds a path.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Volume {
    /// Where it is mounted, such as `/` or `/Volumes/Storage`.
    pub mount_point: PathBuf,
    /// It does not keep who owns a file, as macOS sets up an external disk. Always false on other systems.
    pub ignores_ownership: bool,
}

/// The machine. [`SystemOs`] is the real one.
///
/// Every method is one system call and none retries: a caller handles [`io::ErrorKind::Interrupted`] itself.
#[allow(
    clippy::missing_errors_doc,
    reason = "each method fails when the machine refuses the call"
)]
pub trait Os: Send + Sync {
    /// Opens `path`.
    fn open(&self, path: &Path, how: OpenHow) -> io::Result<File>;
    /// Reads at the file's position. Returns 0 at the end of the file.
    fn read(&self, file: &File, buffer: &mut [u8]) -> io::Result<usize>;
    /// Writes at the file's position. Returns how much was taken, which can be less than all.
    fn write(&self, file: &File, data: &[u8]) -> io::Result<usize>;
    /// Writes at `offset`. Returns how much was taken, which can be less than all.
    fn write_at(&self, file: &File, data: &[u8], offset: u64) -> io::Result<usize>;
    /// Cuts or extends the file to `size` bytes.
    fn truncate(&self, file: &File, size: u64) -> io::Result<()>;
    /// Waits until the file's content is on the disk.
    fn sync(&self, file: &File) -> io::Result<()>;
    /// Renames `from` to `to`, replacing a file that is there.
    fn rename(&self, from: &Path, to: &Path) -> io::Result<()>;
    /// Removes a file or a symbolic link.
    fn remove_file(&self, path: &Path) -> io::Result<()>;
    /// Removes a directory with everything in it. A symbolic link inside goes, and what it leads to stays.
    fn remove_dir_all(&self, path: &Path) -> io::Result<()>;
    /// Creates one directory. The mode only applies on Unix, before the process umask.
    fn create_dir(&self, path: &Path, mode: u32) -> io::Result<()>;
    /// The names in a directory, in no particular order.
    fn read_dir(&self, path: &Path) -> io::Result<Vec<OsString>>;
    /// Sets the permission bits of what `path` leads to. Does nothing on Windows, where access follows the folder.
    fn set_mode(&self, path: &Path, mode: u32) -> io::Result<()>;
    /// Sets the permission bits of an open file. Does nothing on Windows, where access follows the folder.
    fn set_file_mode(&self, file: &File, mode: u32) -> io::Result<()>;
    /// Describes what `path` leads to, through symbolic links.
    fn metadata(&self, path: &Path) -> io::Result<FileInfo>;
    /// Describes the entry at `path` itself, also when it is a symbolic link.
    fn symlink_metadata(&self, path: &Path) -> io::Result<FileInfo>;
    /// Describes an open file.
    fn file_metadata(&self, file: &File) -> io::Result<FileInfo>;
    /// Succeeds when this user may execute `path`. On Windows, when it exists.
    fn check_executable(&self, path: &Path) -> io::Result<()>;
    /// Takes the only lock on the file (`flock` on Unix), waiting for other holders. Closing the file releases it.
    ///
    /// Take one lock per open file. A second one replaces the first on Unix, and on Windows waits for it for ever.
    fn lock_exclusive(&self, file: &File) -> io::Result<()>;
    /// Like [`Os::lock_exclusive`], but fails with [`io::ErrorKind::WouldBlock`] instead of waiting.
    fn try_lock_exclusive(&self, file: &File) -> io::Result<()>;
    /// Takes a lock that others may share, or fails with [`io::ErrorKind::WouldBlock`].
    fn try_lock_shared(&self, file: &File) -> io::Result<()>;
    /// Room on the file system that holds `path`, which must be a directory on Windows.
    fn disk_space(&self, path: &Path) -> io::Result<DiskSpace>;
    /// Whether nothing can be written to the volume that holds `path`, such as a disk image. Always false on Windows, where
    /// nothing asks yet.
    fn is_read_only_volume(&self, path: &Path) -> io::Result<bool>;
    /// The volume that holds `path`, which must exist.
    fn volume(&self, path: &Path) -> io::Result<Volume>;
    /// Fills `buffer` with unpredictable bytes.
    fn random(&self, buffer: &mut [u8]) -> io::Result<()>;
    /// The user id this process acts as; always 0 on Windows, which has none.
    fn effective_user(&self) -> u32;
}

/// The machine kinhin runs on.
#[derive(Debug, Clone, Copy, Default)]
pub struct SystemOs;

impl Os for SystemOs {
    fn open(&self, path: &Path, how: OpenHow) -> io::Result<File> {
        how.options().open(path)
    }

    fn read(&self, mut file: &File, buffer: &mut [u8]) -> io::Result<usize> {
        file.read(buffer)
    }

    fn write(&self, mut file: &File, data: &[u8]) -> io::Result<usize> {
        file.write(data)
    }

    fn write_at(&self, file: &File, data: &[u8], offset: u64) -> io::Result<usize> {
        platform::write_at(file, data, offset)
    }

    fn truncate(&self, file: &File, size: u64) -> io::Result<()> {
        file.set_len(size)
    }

    fn sync(&self, file: &File) -> io::Result<()> {
        file.sync_all()
    }

    fn rename(&self, from: &Path, to: &Path) -> io::Result<()> {
        fs::rename(from, to)
    }

    fn remove_file(&self, path: &Path) -> io::Result<()> {
        fs::remove_file(path)
    }

    fn remove_dir_all(&self, path: &Path) -> io::Result<()> {
        fs::remove_dir_all(path)
    }

    fn create_dir(&self, path: &Path, mode: u32) -> io::Result<()> {
        platform::create_dir(path, mode)
    }

    fn read_dir(&self, path: &Path) -> io::Result<Vec<OsString>> {
        fs::read_dir(path).and_then(|entries| entries.map(|entry| entry.map(|entry| entry.file_name())).collect())
    }

    fn set_mode(&self, path: &Path, mode: u32) -> io::Result<()> {
        platform::set_mode(path, mode)
    }

    fn set_file_mode(&self, file: &File, mode: u32) -> io::Result<()> {
        platform::set_file_mode(file, mode)
    }

    fn metadata(&self, path: &Path) -> io::Result<FileInfo> {
        fs::metadata(path).map(FileInfo::from)
    }

    fn symlink_metadata(&self, path: &Path) -> io::Result<FileInfo> {
        fs::symlink_metadata(path).map(FileInfo::from)
    }

    fn file_metadata(&self, file: &File) -> io::Result<FileInfo> {
        file.metadata().map(FileInfo::from)
    }

    fn check_executable(&self, path: &Path) -> io::Result<()> {
        if runtime_guard::is_hidden(path) {
            return Err(io::ErrorKind::NotFound.into());
        }
        platform::check_executable(path)
    }

    fn lock_exclusive(&self, file: &File) -> io::Result<()> {
        platform::lock_exclusive(file)
    }

    fn try_lock_exclusive(&self, file: &File) -> io::Result<()> {
        platform::try_lock_exclusive(file)
    }

    fn try_lock_shared(&self, file: &File) -> io::Result<()> {
        platform::try_lock_shared(file)
    }

    fn disk_space(&self, path: &Path) -> io::Result<DiskSpace> {
        platform::disk_space(path)
    }

    fn is_read_only_volume(&self, path: &Path) -> io::Result<bool> {
        platform::is_read_only_volume(path)
    }

    fn volume(&self, path: &Path) -> io::Result<Volume> {
        platform::volume(path)
    }

    fn random(&self, buffer: &mut [u8]) -> io::Result<()> {
        getrandom::fill(buffer).map_err(io::Error::from)
    }

    fn effective_user(&self) -> u32 {
        platform::effective_user()
    }
}
