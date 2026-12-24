//! The messages of one signal that a collector has not taken yet, the oldest first.
//!
//! In memory they are lost with the process. With `telemetry.persist` each is a file of its own, so the next daemon sends
//! what this one could not. The files hold names of jobs and repositories, so only the owner can read them.

use std::collections::VecDeque;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use std::{convert, io};

use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::read_bounded;
use tokio::task::spawn_blocking;

/// How much may wait in memory.
const MOST_IN_MEMORY: usize = 8 * 1024 * 1024;
/// How much may wait on disk. `TelemetryTransport.maxQueueBytes`.
const MOST_ON_DISK: u64 = 32 * 1024 * 1024;
/// What is older is not sent any more. `TelemetryTransport.maxQueueAge`.
const OLDEST: Duration = Duration::from_hours(12);
/// The files of this queue. Swift's daemon keeps its own beside them, which only it can read.
const ENDING: &str = ".otlp";

/// Where the messages wait.
pub(super) enum Outbox {
    /// In memory.
    Memory(VecDeque<Vec<u8>>),
    /// On disk.
    Disk(Folder),
}

impl Outbox {
    /// Adds `message` as the newest. The oldest ones make room for it.
    pub(super) async fn add(&mut self, message: Vec<u8>, now: SystemTime) -> Result<(), String> {
        match self {
            Self::Memory(messages) => {
                messages.push_back(message);
                while messages.iter().map(Vec::len).sum::<usize>() > MOST_IN_MEMORY {
                    messages.pop_front();
                }
                Ok(())
            }
            Self::Disk(folder) => folder.run(move |folder| folder.add(&message, now)).await,
        }
    }

    /// The oldest message.
    pub(super) async fn oldest(&self, now: SystemTime) -> Result<Option<Vec<u8>>, String> {
        match self {
            Self::Memory(messages) => Ok(messages.front().cloned()),
            Self::Disk(folder) => folder.run(move |folder| folder.oldest(now)).await,
        }
    }

    /// Takes out the oldest message.
    pub(super) async fn remove_oldest(&mut self) -> Result<(), String> {
        match self {
            Self::Memory(messages) => {
                messages.pop_front();
                Ok(())
            }
            Self::Disk(folder) => folder.run(Folder::remove_oldest).await,
        }
    }
}

/// A folder with a file for each message. Its methods wait for the disk.
#[derive(Clone)]
pub(super) struct Folder {
    os: Arc<dyn Os>,
    path: PathBuf,
}

impl Folder {
    /// Makes the folder unless it is there.
    pub(super) fn open(os: Arc<dyn Os>, path: PathBuf) -> Result<Self, kinhin_core::Error> {
        create_private_directory(&*os, &path)?;
        Ok(Self { os, path })
    }

    async fn run<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Self) -> Result<T, kinhin_core::Error> + Send + 'static,
    ) -> Result<T, String> {
        let folder = self.clone();
        let path = self.path.clone();
        let done = spawn_blocking(move || work(&folder)).await;
        let done = done.map_err(io::Error::from).map_err(kinhin_core::Error::from);
        done.and_then(convert::identity)
            // The reason first: problems that begin the same are logged as one, and a path can be long.
            .map_err(|why| format!("telemetry.persist: {why}: {}", path.display()))
    }

    /// The files, the oldest first: each is called after the time it was written.
    fn files(&self) -> Result<Vec<PathBuf>, kinhin_core::Error> {
        let names = self.os.read_dir(&self.path)?.into_iter();
        let is_own = |name: &PathBuf| name.to_string_lossy().ends_with(ENDING);
        let mut files: Vec<_> = names.map(PathBuf::from).filter(is_own).collect();
        files.sort_unstable();
        Ok(files.into_iter().map(|name| self.path.join(name)).collect())
    }

    fn add(&self, message: &[u8], now: SystemTime) -> Result<(), kinhin_core::Error> {
        let since = now.duration_since(UNIX_EPOCH).unwrap_or_default();
        write_private_file(&*self.os, message, &self.path.join(name(since)))?;
        let mut files = self.files()?;
        let size = |file: &PathBuf| self.os.metadata(file).map_or(0, |info| info.size);
        let mut total: u64 = files.iter().map(size).sum();
        for oldest in files.drain(..) {
            if total <= MOST_ON_DISK {
                break;
            }
            total = total.saturating_sub(size(&oldest));
            self.os.remove_file(&oldest)?;
        }
        Ok(())
    }

    fn oldest(&self, now: SystemTime) -> Result<Option<Vec<u8>>, kinhin_core::Error> {
        let since = now.duration_since(UNIX_EPOCH).unwrap_or_default();
        let too_old = self.path.join(name(since.saturating_sub(OLDEST)));
        for file in self.files()? {
            if file >= too_old {
                return read_bounded(&*self.os, &file, MOST_ON_DISK).map(Some);
            }
            self.os.remove_file(&file)?;
        }
        Ok(None)
    }

    fn remove_oldest(&self) -> Result<(), kinhin_core::Error> {
        if let Some(oldest) = self.files()?.first() {
            self.os.remove_file(oldest)?;
        }
        Ok(())
    }
}

/// The name of a file written `since` 1970. The digits are as many for each, so that names sort by time.
fn name(since: Duration) -> String {
    format!("{:024}{ENDING}", since.as_nanos())
}

/// The folder of `signal` for the support directory.
pub(super) fn folder_of(support: &Path, signal: &str) -> PathBuf {
    support.join("telemetry-queue").join(signal)
}

#[cfg(test)]
mod tests {
    use std::io::ErrorKind;

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    fn at(seconds: u64) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(seconds)
    }

    fn on_disk(os: &Arc<FaultyOs>, support: &TempDir) -> Outbox {
        let path = folder_of(support.path(), "traces");
        Outbox::Disk(Folder::open(os.clone(), path).unwrap())
    }

    /// Everything in `outbox`, which is empty then.
    async fn drain(outbox: &mut Outbox, now: SystemTime) -> Vec<Vec<u8>> {
        let mut messages = Vec::new();
        while let Some(message) = outbox.oldest(now).await.unwrap() {
            messages.push(message);
            outbox.remove_oldest().await.unwrap();
        }
        messages
    }

    #[tokio::test]
    async fn messages_come_out_as_they_went_in() {
        let (support, os) = (TempDir::new().unwrap(), Arc::new(FaultyOs::new()));
        for mut outbox in [Outbox::Memory(VecDeque::new()), on_disk(&os, &support)] {
            outbox.remove_oldest().await.unwrap();
            for number in [1, 2, 3] {
                outbox.add(vec![number], at(number.into())).await.unwrap();
            }
            assert_eq!(drain(&mut outbox, at(4)).await, [[1], [2], [3]]);
        }
    }

    /// `testQueueSurvivesARestart` and the limits of the queue.
    #[tokio::test]
    async fn the_next_daemon_finds_what_is_left_and_not_too_old() {
        let (support, os) = (TempDir::new().unwrap(), Arc::new(FaultyOs::new()));
        let mut first = on_disk(&os, &support);
        first.add(vec![1], at(10)).await.unwrap();
        first.add(vec![2], at(20)).await.unwrap();
        // Swift's daemon has another format.
        let folder = folder_of(support.path(), "traces");
        std::fs::write(folder.join("812345678000"), "swift").unwrap();
        let mut next = on_disk(&os, &support);
        let later = at(20) + OLDEST;
        assert_eq!(drain(&mut next, later).await, [[2]]);
        let left: Vec<_> = std::fs::read_dir(folder).unwrap().collect();
        assert_eq!(left.len(), 1, "only the file of the other daemon");
    }

    #[tokio::test]
    async fn the_oldest_make_room() {
        let (support, os) = (TempDir::new().unwrap(), Arc::new(FaultyOs::new()));
        let most_on_disk = usize::try_from(MOST_ON_DISK).unwrap();
        for (mut outbox, most) in [
            (Outbox::Memory(VecDeque::new()), MOST_IN_MEMORY),
            (on_disk(&os, &support), most_on_disk),
        ] {
            for number in [1, 2, 3] {
                outbox.add(vec![number; most / 2], at(number.into())).await.unwrap();
            }
            let left = drain(&mut outbox, at(4)).await;
            let left: Vec<_> = left.iter().map(|message| message[0]).collect();
            assert_eq!(left, [2, 3]);
        }
    }

    #[tokio::test]
    async fn a_disk_that_fails_is_a_problem_with_words() {
        let (support, os) = (TempDir::new().unwrap(), Arc::new(FaultyOs::new()));
        let mut outbox = on_disk(&os, &support);
        os.fail(Call::Rename, 1, ErrorKind::StorageFull);
        let why = outbox.add(vec![1], at(1)).await.unwrap_err();
        assert!(why.starts_with("telemetry.persist: "));
        for call in [Call::ReadDir, Call::RemoveFile] {
            outbox.add(vec![1], at(1)).await.unwrap();
            os.fail(call, 1, ErrorKind::PermissionDenied);
            // Too old by now, so it has to go.
            assert!(outbox.oldest(at(2) + OLDEST).await.is_err());
        }
        os.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);
        assert!(outbox.remove_oldest().await.is_err());
        os.fail(Call::ReadDir, 1, ErrorKind::PermissionDenied);
        assert!(outbox.remove_oldest().await.is_err());
        os.fail(Call::ReadDir, 1, ErrorKind::PermissionDenied);
        assert!(outbox.add(vec![2], at(2)).await.is_err());
        let half = usize::try_from(MOST_ON_DISK).unwrap() / 2;
        outbox.add(vec![3; half], at(3)).await.unwrap();
        os.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);
        assert!(outbox.add(vec![4; half], at(4)).await.is_err());
        let file = support.path().join("telemetry-queue");
        std::fs::remove_dir_all(&file).unwrap();
        std::fs::write(&file, "").unwrap();
        assert!(Folder::open(os, folder_of(support.path(), "logs")).is_err());
    }
}
