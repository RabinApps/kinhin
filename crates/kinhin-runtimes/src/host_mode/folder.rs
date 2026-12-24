//! The folder of an instance, with one folder in it for each runner:
//! `host-instances/<instance>/gitea-1/{kinhin-processes.json,daemon.pid,daemon.log,…}`.

use std::fs;
use std::io;
use std::path::Path;
use std::thread::sleep;
use std::time::Duration;

use kinhin_core::os::{FileKind, Os};
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;

use super::processes::{Record, earlier_daemon};

/// The processes of a runner.
const RECORD: &str = "kinhin-processes.json";
/// The number of the runner agent. All that the Swift engine writes, and what it reads to stop a runner of ours.
const DAEMON_PID: &str = "daemon.pid";
/// Far more than either file holds.
const MAX_BYTES: u64 = 64 * 1024;
/// How often a folder is removed again when that fails, and how long in between. Windows still holds the files of a
/// process for a moment after its end.
const REMOVALS: u32 = 10;
const REMOVAL_PAUSE: Duration = Duration::from_millis(200);

/// Writes down the processes of the runner in `folder`.
pub(super) fn write_record(os: &dyn Os, folder: &Path, record: &Record) -> io::Result<()> {
    // A struct of texts and numbers can always be written.
    let text = serde_json::to_vec(record).unwrap_or_default();
    let written = write_private_file(os, &text, &folder.join(RECORD));
    let written = written.and_then(|()| match &record.runner {
        Some(runner) => write_private_file(os, format!("{}\n", runner.pid).as_bytes(), &folder.join(DAEMON_PID)),
        None => Ok(()),
    });
    written.map_err(system_error)
}

/// The processes of all runners in the folder of an instance. `None` when there is no such folder. A runner that did
/// not start yet has no record.
pub(super) fn read_records(os: &dyn Os, instance: &Path) -> io::Result<Option<Vec<Record>>> {
    match os.read_dir(instance) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
        names => names.and_then(|names| {
            let records = names.iter().map(|name| read_record(os, &instance.join(name)));
            records
                .filter_map(Result::transpose)
                .collect::<Result<_, _>>()
                .map(Some)
        }),
    }
}

fn read_record(os: &dyn Os, runner: &Path) -> io::Result<Option<Record>> {
    let record = read(os, &runner.join(RECORD))?;
    if let Some(record) = record.as_deref().and_then(|text| serde_json::from_str(text).ok()) {
        return Ok(Some(record));
    }
    // Written by the Swift engine, or damaged.
    read(os, &runner.join(DAEMON_PID)).map(|pid| {
        pid.map(|pid| Record {
            supervisor: None,
            runner: pid.trim().parse().ok().and_then(earlier_daemon),
        })
    })
}

/// The text of a small file. `None` when there is none. Fails when nobody can tell.
fn read(os: &dyn Os, file: &Path) -> io::Result<Option<String>> {
    // Windows calls that a refused access.
    let is_folder = || os.metadata(file).is_ok_and(|info| info.kind == FileKind::Directory);
    match read_bounded(os, file, MAX_BYTES) {
        Ok(bytes) => Ok(Some(String::from_utf8_lossy(&bytes).into_owned())),
        Err(kinhin_core::Error::Os(error)) if !is_missing(&error) && !is_folder() => Err(error),
        // Missing, or a job put something else in its place.
        Err(_) => Ok(None),
    }
}

fn is_missing(error: &io::Error) -> bool {
    matches!(error.kind(), io::ErrorKind::NotFound | io::ErrorKind::NotADirectory)
}

/// Removes `folder` with all that is in it. One that is not there is fine.
pub(super) fn remove(os: &dyn Os, folder: &Path) -> io::Result<()> {
    let mut left = REMOVALS;
    loop {
        match fs::remove_dir_all(folder) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(()),
            Err(_) if left > 0 => {}
            result => return result,
        }
        left -= 1;
        unlock(os, folder);
        sleep(REMOVAL_PAUSE);
    }
}

/// Makes every folder in `folder` one that can be emptied. Some tools make theirs read-only, such as Go's module cache.
fn unlock(os: &dyn Os, folder: &Path) {
    let mut folders = vec![folder.to_path_buf()];
    while let Some(folder) = folders.pop() {
        // What fails here shows in the next attempt to remove it. Links are not followed: they can lead anywhere.
        let kind = os.symlink_metadata(&folder).map(|info| info.kind);
        if kind.is_ok_and(|kind| kind == FileKind::Directory) {
            let _ = os.set_mode(&folder, 0o700);
            let names = os.read_dir(&folder).unwrap_or_default();
            folders.extend(names.iter().map(|name| folder.join(name)));
        }
    }
}

/// The system's own error where there is one.
pub(super) fn system_error(error: kinhin_core::Error) -> io::Error {
    match error {
        kinhin_core::Error::Os(error) => error,
        other => io::Error::other(other),
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::os::SystemOs;

    use super::*;

    #[test]
    fn a_folder_that_cannot_be_removed_is_an_error() {
        // No system takes such a name.
        let error = remove(&SystemOs, Path::new("a\0b")).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::InvalidInput);
    }

    #[test]
    fn unlocking_does_not_follow_links() {
        let disk = tempfile::tempdir().unwrap();
        let (instance, other) = (disk.path().join("instance"), disk.path().join("other"));
        let inner = instance.join("a/b");
        fs::create_dir_all(&inner).unwrap();
        fs::create_dir(&other).unwrap();
        for folder in [&inner, &instance.join("a"), &other] {
            SystemOs.set_mode(folder, 0o500).unwrap();
        }
        fs::write(instance.join("file"), "").unwrap();
        #[cfg(unix)]
        std::os::unix::fs::symlink(&other, instance.join("link")).unwrap();
        unlock(&SystemOs, &instance);
        #[cfg(unix)]
        {
            let mode = |folder: &Path| SystemOs.metadata(folder).unwrap().mode & 0o777;
            assert_eq!(
                [mode(&inner), mode(&instance.join("a")), mode(&other)],
                [0o700, 0o700, 0o500]
            );
        }
    }

    #[test]
    fn an_error_of_the_system_stays_one() {
        let error = system_error(kinhin_core::Error::Os(io::ErrorKind::NotFound.into()));
        assert_eq!(error.kind(), io::ErrorKind::NotFound);
        assert_eq!(
            system_error(kinhin_core::Error::NotADirectory).to_string(),
            "not a directory"
        );
    }
}
