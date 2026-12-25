//! Replaces the folder of an unpacked archive, on Linux.
//!
//! The new version is unpacked beside the old one, reaches the disk, and says its version. Then the two folders change their
//! names in one step of the file system. So a crash at any moment leaves the old version or the new one, never a mix, and
//! the path that the daemon's unit names always leads to a program. The old version stays beside it as `NAME.previous`.

use std::collections::BTreeSet;
use std::ffi::OsString;
use std::fs::{self, File};
use std::io::{self, Read};
use std::path::{Path, PathBuf};
use std::time::Duration;

use flate2::read::GzDecoder;
use rustix::fs::{Access, CWD, RenameFlags, access, renameat_with};
use tar::EntryType;
use tokio_util::sync::CancellationToken;

use super::{OnProgress, Origin, Progress, ReleaseVersion, Staging, UpdateError, Updater, blocking, remove};
use crate::command::Command;
use crate::os::{FileInfo, Os};
use crate::private_file::PRIVATE_DIRECTORY_MODE;

/// How long the new program may take to say its version.
const ANSWER_TIME: Duration = Duration::from_secs(30);

/// The folder in the archive, and the program in that folder.
const NAME: &str = "kinhin";
/// What a version has in its folder. Anything else is the user's.
const PARTS: &[&str] = &[
    "LICENSE",
    "NOTICE",
    "README.txt",
    "THIRD-PARTY-NOTICES",
    "data",
    "install-method",
    "kinhin",
    "kinhin_app",
    "lib",
];
/// Five times what is in it.
const MAX_UNPACKED: u64 = 2 << 30;
/// As in the packages: everyone may use it, and only its owner can change it.
const PROGRAM_MODE: u32 = 0o755;
const FILE_MODE: u32 = 0o644;
/// Others may write.
const OTHERS_WRITE: u32 = 0o002;
const GROUP_WRITES: u32 = 0o020;
/// In a folder with this bit nobody can rename or remove what belongs to someone else, as in `/tmp`.
const STICKY: u32 = 0o1000;

/// The folder of `program`, if this user may replace it and nobody else can change what is in it.
pub(super) fn replaceable(os: &dyn Os, program: &Path) -> Result<PathBuf, UpdateError> {
    let folder = program.parent().unwrap_or(program);
    let parent = folder.parent().unwrap_or(folder);
    if !is_ours(os, &os.metadata(folder)?) {
        return Err(UpdateError::SharedFolder(folder.to_owned()));
    }
    for above in parent.ancestors() {
        let info = os.metadata(above)?;
        let is_sticky = info.mode & STICKY != 0 && is_owned(os, &info);
        if !is_ours(os, &info) && !is_sticky {
            return Err(UpdateError::SharedFolder(above.to_owned()));
        }
    }
    for changed in [folder, parent] {
        if access(changed, Access::WRITE_OK | Access::EXEC_OK).is_err() {
            return Err(UpdateError::ReadOnlyFolder(changed.to_owned()));
        }
    }
    let previous = previous(folder);
    // Another version that kinhin put aside may go. Anything else with that name is not ours.
    if os.symlink_metadata(&previous).is_ok() && Origin::detect(os, &previous.join(NAME)) != Origin::Tar {
        return Err(UpdateError::InTheWay(previous));
    }
    Ok(folder.to_owned())
}

/// Whether only its owner and root can change what is in a folder, and the owner is this user or root. Many systems give
/// each user a group of their own with the same number, and let that write; it counts as the user.
fn is_ours(os: &dyn Os, info: &FileInfo) -> bool {
    let is_private_group = info.group == info.owner;
    let is_shared = info.mode & OTHERS_WRITE != 0 || (info.mode & GROUP_WRITES != 0 && !is_private_group);
    !is_shared && is_owned(os, info)
}

/// Stricter than for kinhin's own files: root must not run a program that an ordinary user can replace.
fn is_owned(os: &dyn Os, info: &FileInfo) -> bool {
    info.owner == 0 || info.owner == os.effective_user()
}

/// Beside `folder`, because a rename cannot leave the file system.
fn sibling(folder: &Path, before: &str, after: &str) -> PathBuf {
    let mut name = OsString::from(before);
    name.push(folder.file_name().unwrap_or_default());
    name.push(after);
    folder.with_file_name(name)
}

pub(super) fn staging(folder: &Path) -> PathBuf {
    sibling(folder, ".", ".update")
}

fn previous(folder: &Path) -> PathBuf {
    sibling(folder, "", ".previous")
}

impl Updater {
    /// Puts what is in `package` in the place of `folder`.
    pub(super) async fn replace(
        &self,
        version: &ReleaseVersion,
        package: File,
        staging: Staging,
        folder: PathBuf,
        cancel: &CancellationToken,
        on_progress: &mut OnProgress<'_>,
    ) -> Result<(), UpdateError> {
        let (os, into) = (self.os.clone(), staging.path.join("new"));
        let fresh = blocking(move || {
            os.create_dir(&into, PRIVATE_DIRECTORY_MODE)?;
            unpack(&*os, package, &into, MAX_UNPACKED)
        });
        let fresh = fresh.await?;
        self.ask_version(&fresh.join(NAME), version, cancel).await?;
        on_progress(Progress::Install);
        let os = self.os.clone();
        // With the staging folder, which must not go before this is done, whoever waits for it.
        blocking(move || swap(&*os, &fresh, &folder, staging)).await
    }

    /// Runs the new `program` once: one that does not start here must not replace one that does.
    async fn ask_version(
        &self,
        program: &Path,
        version: &ReleaseVersion,
        cancel: &CancellationToken,
    ) -> Result<(), UpdateError> {
        let command = Command {
            timeout: ANSWER_TIME,
            ..Command::new(program, ["--version"])
        };
        let answer = self.runner.run(&command, cancel).await?;
        let expected = format!("kinhin {version}");
        if answer.succeeded() && answer.stdout.trim() == expected {
            return Ok(());
        }
        let text = format!(
            "the new program does not say that it is '{expected}' (exit {}): {}{}",
            answer.exit_code,
            answer.stdout.trim(),
            answer.stderr.trim()
        );
        Err(UpdateError::BadPackage(text))
    }
}

fn swap(os: &dyn Os, fresh: &Path, folder: &Path, staging: Staging) -> Result<(), UpdateError> {
    let is_known = |name: &OsString| PARTS.iter().any(|part| name == part);
    let new: BTreeSet<_> = os.read_dir(fresh)?.into_iter().collect();
    let old = os.read_dir(folder)?;
    if let Some(stranger) = old.iter().find(|name| !new.contains(*name) && !is_known(name)) {
        return Err(UpdateError::InTheWay(folder.join(stranger)));
    }
    let previous = previous(folder);
    remove(os, &previous)?;
    renameat_with(CWD, fresh, CWD, folder, RenameFlags::EXCHANGE).map_err(io::Error::from)?;
    // The new version is in its place. Nothing that fails now changes that.
    let _ = sync_folder(folder.parent().unwrap_or(folder));
    let _ = os.rename(fresh, &previous);
    drop(staging);
    Ok(())
}

/// Unpacks `package` into the empty folder `into`, and returns the folder with the new version. Nothing gets out of `into`:
/// only folders and new files below its one folder are taken. All of it is on the disk afterwards.
fn unpack(os: &dyn Os, package: File, into: &Path, limit: u64) -> Result<PathBuf, UpdateError> {
    let reader = Limited {
        inner: GzDecoder::new(package),
        left: limit,
    };
    let mut archive = tar::Archive::new(reader);
    let entries = archive.entries().map_err(UpdateError::Disk);
    entries.and_then(|entries| write_all(os, entries, into))
}

/// Writes what is in an archive.
fn write_all(os: &dyn Os, entries: tar::Entries<'_, impl Read>, into: &Path) -> Result<PathBuf, UpdateError> {
    let mut folders = BTreeSet::from([into.to_owned()]);
    for entry in entries {
        let mut entry = entry?;
        let name = String::from_utf8_lossy(&entry.path_bytes()).into_owned();
        let misplaced = || UpdateError::BadPackage(format!("the archive has '{name}', which does not belong there"));
        let path = into.join(inside(&name).ok_or_else(misplaced)?);
        match entry.header().entry_type() {
            EntryType::Directory => fs::create_dir_all(&path)?,
            EntryType::Regular => {
                let is_program = entry.header().mode().is_ok_and(|mode| mode & 0o111 != 0);
                write(os, &mut entry, &path, is_program)?;
            }
            _ => return Err(misplaced()),
        }
        let above = path
            .ancestors()
            .take_while(|above| *above != into)
            .filter(|above| above.is_dir());
        folders.extend(above.map(Path::to_owned));
    }
    // From the inside out.
    for folder in folders.iter().rev() {
        os.set_mode(folder, PROGRAM_MODE).and_then(|()| sync_folder(folder))?;
    }
    let fresh = into.join(NAME);
    if Origin::detect(os, &fresh.join(NAME)) != Origin::Tar {
        let text = "the archive is not one of kinhin for Linux".to_owned();
        return Err(UpdateError::BadPackage(text));
    }
    Ok(fresh)
}

/// The path that `name` stands for, or `None` when it is not in the folder that the archive has.
fn inside(name: &str) -> Option<PathBuf> {
    let parts: Vec<_> = name.split('/').filter(|part| !matches!(*part, "" | ".")).collect();
    let is_plain = !name.starts_with('/') && !name.contains('\0') && !parts.contains(&"..");
    (is_plain && parts.first() == Some(&NAME)).then(|| parts.iter().collect())
}

/// Writes a file that is not there yet, down to the disk.
fn write(os: &dyn Os, content: &mut dyn Read, path: &Path, is_program: bool) -> io::Result<()> {
    let mode = if is_program { PROGRAM_MODE } else { FILE_MODE };
    fs::create_dir_all(path.parent().unwrap_or(path))
        .and_then(|()| File::create_new(path))
        .and_then(|mut file| io::copy(content, &mut file).map(|_| file))
        .and_then(|file| os.set_file_mode(&file, mode).and_then(|()| os.sync(&file)))
}

/// Has the names in a folder written to the disk.
fn sync_folder(folder: &Path) -> io::Result<()> {
    File::open(folder).and_then(|folder| folder.sync_all())
}

/// Reads no more than `left` bytes, and says so instead of ending: a small archive can hold a file that fills the disk.
struct Limited<R> {
    inner: R,
    left: u64,
}

impl<R: Read> Read for Limited<R> {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        let count = self.inner.read(buffer)?;
        let left = u64::try_from(count).ok().and_then(|count| self.left.checked_sub(count));
        self.left = left.ok_or_else(|| io::Error::other("the archive holds more than kinhin has"))?;
        Ok(count)
    }
}

#[cfg(test)]
mod tests;
