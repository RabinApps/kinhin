//! The files of the ledger and the locks on them.

use std::collections::BTreeMap;
use std::ffi::OsStr;
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_core::Error;
use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::log::Log;
use kinhin_core::os::{OpenHow, Os};
use kinhin_core::private_file::{PRIVATE_FILE_MODE, create_private_directory};
use kinhin_core::state_file::read_bounded;
use serde::Serialize;
use serde::de::DeserializeOwned;

use super::LedgerError;

/// A record is about a hundred bytes. The limit only stops a planted file from using all memory.
const MAX_RECORD_BYTES: u64 = 64 * 1024;

/// The two kinds of records.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub(super) enum Folder {
    /// One file for each instance.
    Leases,
    /// One file for each place in line.
    Waiting,
}

impl Folder {
    const fn name(self) -> &'static str {
        match self {
            Self::Leases => "leases",
            Self::Waiting => "waiting",
        }
    }
}

/// What a file of the ledger holds.
pub(super) trait Record: Serialize + DeserializeOwned {
    /// Where its files are.
    const FOLDER: Folder;

    /// The name of its file, without `.json`.
    fn name(&self) -> &str;
}

/// The records of one folder.
pub(super) struct Records<R> {
    /// Those whose owner is alive.
    pub(super) live: Vec<R>,
    /// Those whose owner is dead, or let go of them.
    pub(super) dead: Vec<R>,
}

/// Which file is locked to say that the owner of a record is alive.
#[derive(Clone, Copy, Debug)]
pub(super) enum LockPlace {
    /// The record itself, as in Swift.
    InRecord,
    /// `<name>.lock` next to it.
    Beside,
}

impl LockPlace {
    /// A lock on Windows also keeps everyone else from reading the file.
    pub(super) const CURRENT: Self = if cfg!(windows) { Self::Beside } else { Self::InRecord };

    fn lock_path(self, record: &Path) -> PathBuf {
        match self {
            Self::InRecord => record.to_path_buf(),
            Self::Beside => record.with_extension("lock"),
        }
    }
}

/// A record of this process, locked until this is dropped.
pub(super) struct Held {
    lock: FileLock,
    /// The record, when the lock is on another file.
    record: Option<File>,
}

impl Held {
    fn open(os: &dyn Os, path: &Path, place: LockPlace) -> io::Result<Self> {
        // Never waits: the file is new or its owner is dead, unless someone else uses the name.
        let lock = FileLock::acquire(os, &place.lock_path(path), IfHeld::Fail)?;
        let mode = PRIVATE_FILE_MODE;
        let record = match place {
            LockPlace::InRecord => None,
            LockPlace::Beside => Some(os.open(path, OpenHow::OpenOrCreate { mode })?),
        };
        Ok(Self { lock, record })
    }

    /// Replaces the content in place: a rename would give the name a new file that is not locked.
    fn write(&self, os: &dyn Os, data: &[u8]) -> io::Result<()> {
        let file = self.record.as_ref().unwrap_or(self.lock.file());
        let mut written = 0;
        while let Some(rest) = data.get(written..).filter(|rest| !rest.is_empty()) {
            match os.write_at(file, rest, size(written)) {
                Ok(0) => return Err(io::ErrorKind::WriteZero.into()),
                Ok(count) => written += count,
                Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
                Err(error) => return Err(error),
            }
        }
        os.truncate(file, size(written))
    }
}

fn size(bytes: usize) -> u64 {
    u64::try_from(bytes).unwrap_or(u64::MAX)
}

pub(super) struct Files {
    directory: PathBuf,
    os: Arc<dyn Os>,
    log: Log,
    place: LockPlace,
    /// What this process holds. A leaf lock, held only to look something up or change it, never while a file is used.
    held: Mutex<BTreeMap<(Folder, String), Arc<Held>>>,
}

impl Files {
    pub(super) fn new(directory: PathBuf, os: Arc<dyn Os>, log: Log, place: LockPlace) -> Self {
        Self {
            directory,
            os,
            log,
            place,
            held: Mutex::default(),
        }
    }

    /// Does `work` while no other process, and no other thread of this one, uses the ledger.
    pub(super) fn exclusive<T>(&self, work: impl FnOnce() -> Result<T, LedgerError>) -> Result<T, LedgerError> {
        for folder in [Folder::Leases, Folder::Waiting] {
            create_private_directory(&*self.os, &self.folder(folder)).map_err(LedgerError::Folder)?;
        }
        let lock = self.directory.join("ledger.lock");
        let _lock = FileLock::acquire(&*self.os, &lock, IfHeld::Wait).map_err(LedgerError::Lock)?;
        work()
    }

    /// As [`Files::exclusive`], for work whose failure changes nothing for the caller. `what` names it in the log.
    pub(super) fn best_effort(&self, what: &str, work: impl FnOnce() -> Result<(), LedgerError>) {
        let done = self.exclusive(work);
        self.log_failure(what, done);
    }

    /// Writes `record` and keeps its file locked. Only within [`Files::exclusive`].
    pub(super) fn write<R: Record>(&self, record: &R) -> Result<(), LedgerError> {
        let name = record.name();
        if !is_plain(name) {
            return Err(LedgerError::InvalidName(name.to_owned()));
        }
        self.held_or_new(R::FOLDER, name)
            .and_then(|held| {
                serde_json::to_vec(record)
                    .map_err(io::Error::from)
                    .and_then(|data| held.write(&*self.os, &data))
            })
            .map_err(|source| LedgerError::Write {
                name: name.to_owned(),
                source,
            })
    }

    fn held_or_new(&self, folder: Folder, name: &str) -> io::Result<Arc<Held>> {
        let key = (folder, name.to_owned());
        if let Some(held) = self.held().get(&key) {
            return Ok(Arc::clone(held));
        }
        let held = Arc::new(Held::open(&*self.os, &self.record(folder, name), self.place)?);
        self.held().insert(key, Arc::clone(&held));
        Ok(held)
    }

    /// Takes the record `name` off the list of what this process holds. It stays locked until the result is dropped.
    pub(super) fn take(&self, folder: Folder, name: &str) -> Option<Arc<Held>> {
        self.held().remove(&(folder, name.to_owned()))
    }

    pub(super) fn held_names(&self, folder: Folder) -> Vec<String> {
        let held = self.held();
        let names = held.keys().filter(|(of, _)| *of == folder);
        names.map(|(_, name)| name.clone()).collect()
    }

    /// Removes the file of a record. Only within [`Files::exclusive`].
    pub(super) fn remove(&self, folder: Folder, name: &str) -> Result<(), LedgerError> {
        self.remove_file(&self.record(folder, name))
    }

    fn remove_file(&self, record: &Path) -> Result<(), LedgerError> {
        let removed = self.os.remove_file(record);
        match self.place {
            LockPlace::InRecord => removed,
            LockPlace::Beside => removed.and_then(|()| self.os.remove_file(&self.place.lock_path(record))),
        }
        .map_err(LedgerError::Remove)
    }

    /// Every record of one kind, in no particular order. Only within [`Files::exclusive`].
    ///
    /// A dead file without a whole record is removed: its owner died while writing it, before it could create anything. One
    /// that the machine does not read just now stays, because it can be all that says who made an instance.
    pub(super) fn read_all<R: Record>(&self) -> Result<Records<R>, LedgerError> {
        let folder = self.folder(R::FOLDER);
        let mut records = Records {
            live: Vec::new(),
            dead: Vec::new(),
        };
        let files = self.os.read_dir(&folder).map_err(LedgerError::Read)?;
        let files = files.iter().map(|name| folder.join(name));
        for file in files.filter(|file| file.extension() == Some(OsStr::new("json"))) {
            let is_alive = is_held(&*self.os, &self.place.lock_path(&file));
            let name = file.file_name().unwrap_or_default().display();
            match self.read::<R>(&file) {
                Ok(Some(record)) if is_alive => records.live.push(record),
                Ok(Some(record)) => records.dead.push(record),
                Ok(None) if is_alive => {}
                Ok(None) => self.log_failure(&format!("removing {name}"), self.remove_file(&file)),
                Err(error) => self.log_failure(&format!("reading {name}"), Err(error)),
            }
        }
        Ok(records)
    }

    /// `None` when the file does not hold the record that its name promises.
    fn read<R: Record>(&self, file: &Path) -> Result<Option<R>, LedgerError> {
        let data = match read_bounded(&*self.os, file, MAX_RECORD_BYTES) {
            Ok(data) => data,
            Err(Error::Os(error)) => return Err(LedgerError::Read(error)),
            // It is no record, whatever it is.
            Err(_) => return Ok(None),
        };
        let record = serde_json::from_slice::<R>(&data).ok();
        Ok(record.filter(|record| file.file_stem() == Some(OsStr::new(record.name()))))
    }

    /// Logs that `what` failed, if it did.
    pub(super) fn log_failure(&self, what: &str, done: Result<(), LedgerError>) {
        if let Err(error) = done {
            self.log.warn("instances", &format!("{what} failed: {error}"));
        }
    }

    fn folder(&self, folder: Folder) -> PathBuf {
        self.directory.join(folder.name())
    }

    fn record(&self, folder: Folder, name: &str) -> PathBuf {
        self.folder(folder).join(format!("{name}.json"))
    }

    fn held(&self) -> MutexGuard<'_, BTreeMap<(Folder, String), Arc<Held>>> {
        self.held.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

/// Whether `name` stays inside its folder, whatever the system.
fn is_plain(name: &str) -> bool {
    let is_allowed = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'-');
    !name.is_empty() && !name.starts_with('.') && name.bytes().all(is_allowed)
}

/// Dates as this folder has them.
pub(super) mod epoch_millis {
    use kinhin_domain::{EpochMillisDate, Timestamp};
    use serde::{Deserialize, Deserializer, Serialize, Serializer};

    #[allow(clippy::trivially_copy_pass_by_ref, reason = "serde passes the field by reference")]
    pub(in crate::ledger) fn serialize<S: Serializer>(date: &Timestamp, serializer: S) -> Result<S::Ok, S::Error> {
        EpochMillisDate::from(*date).serialize(serializer)
    }

    pub(in crate::ledger) fn deserialize<'de, D: Deserializer<'de>>(deserializer: D) -> Result<Timestamp, D::Error> {
        EpochMillisDate::deserialize(deserializer).map(EpochMillisDate::timestamp)
    }
}

/// Both places for the lock, on every system. The rest is in `tests/ledger`, with the place that the system uses.
#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_core::clock::SystemClock;
    use kinhin_core::log::LogOptions;
    use kinhin_core::os::SystemOs;
    use kinhin_core::redact::LogRedactor;
    use kinhin_domain::{RuntimeId, Timestamp};
    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::{TempDir, tempdir};

    use super::*;
    use crate::Lease;

    /// Two processes on one ledger, and the machine of the first.
    fn processes(place: LockPlace) -> (TempDir, Files, Arc<FaultyOs>, Files) {
        let root = tempdir().unwrap();
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::sink()));
        let files = |os| Files::new(root.path().to_path_buf(), os, log.clone(), place);
        let os = Arc::new(FaultyOs::new());
        let (first, second) = (files(os.clone()), files(Arc::new(SystemOs)));
        (root, first, os, second)
    }

    fn lease() -> Lease {
        Lease {
            name: "kinhin-1.x".to_owned(),
            runtime: RuntimeId::Docker,
            is_mac_os: false,
            since: Timestamp::from_unix_seconds(1_797_000_000.0).unwrap(),
        }
    }

    fn read(files: &Files) -> (Vec<Lease>, Vec<Lease>) {
        let records = files.exclusive(|| files.read_all::<Lease>()).unwrap();
        (records.live, records.dead)
    }

    #[test]
    fn a_record_with_its_lock_beside_it_lives_and_dies_with_its_owner() {
        let (root, owner, _, other) = processes(LockPlace::Beside);
        let files = ["json", "lock"].map(|kind| root.path().join(format!("leases/kinhin-1.x.{kind}")));

        owner.exclusive(|| owner.write(&lease())).unwrap();
        assert_eq!(read(&other), (vec![lease()], vec![]));
        let refused = other.exclusive(|| other.write(&lease()));
        assert!(
            matches!(refused, Err(LedgerError::Write { source, .. }) if source.kind() == io::ErrorKind::WouldBlock)
        );

        drop(owner);
        assert_eq!(read(&other), (vec![], vec![lease()]));
        other.exclusive(|| other.write(&lease())).unwrap();
        let held = other.take(Folder::Leases, &lease().name);
        assert!(held.is_some());
        assert!(files.iter().all(|file| file.exists()));
        other.exclusive(|| other.remove(Folder::Leases, &lease().name)).unwrap();
        drop(held);
        assert!(files.iter().all(|file| !file.exists()));
    }

    #[test]
    fn a_dead_record_that_cannot_be_read_now_is_there_later() {
        let (root, other, os, owner) = processes(LockPlace::Beside);
        owner.exclusive(|| owner.write(&lease())).unwrap();
        drop(owner);
        let file = root.path().join("leases/kinhin-1.x.json");
        os.fail_for(&file, Call::Open, 1, io::ErrorKind::Other);
        assert_eq!(read(&other), (vec![], vec![]));
        assert_eq!(read(&other), (vec![], vec![lease()]));
    }

    #[test]
    fn a_dead_record_is_found_wherever_its_lock_was() {
        for place in [LockPlace::InRecord, LockPlace::Beside] {
            let (root, owner, _, other) = processes(place);
            owner.exclusive(|| owner.write(&lease())).unwrap();
            drop(owner);

            assert_eq!(read(&other), (vec![], vec![lease()]), "{place:?}");
            other.exclusive(|| other.remove(Folder::Leases, &lease().name)).unwrap();

            let left = fs::read_dir(root.path().join("leases")).unwrap().count();
            assert_eq!(left, 0, "{place:?}");
        }
    }

    #[test]
    fn a_corrupt_record_goes_with_its_lock() {
        let (root, owner, _, other) = processes(LockPlace::Beside);
        owner.exclusive(|| owner.write(&lease())).unwrap();
        fs::write(root.path().join("leases/kinhin-1.x.json"), "{").unwrap();

        assert_eq!(read(&other), (vec![], vec![]));
        drop(owner);
        assert_eq!(read(&other), (vec![], vec![]));

        assert_eq!(fs::read_dir(root.path().join("leases")).unwrap().count(), 0);
    }

    #[test]
    fn a_record_that_cannot_be_opened_is_not_held() {
        let (_root, owner, os, other) = processes(LockPlace::Beside);
        // After the lock of the ledger and the one of the record.
        os.fail(Call::Open, 3, io::ErrorKind::StorageFull);

        let error = owner.exclusive(|| owner.write(&lease())).unwrap_err();

        assert!(matches!(error, LedgerError::Write { source, .. } if source.kind() == io::ErrorKind::StorageFull));
        assert!(owner.held_names(Folder::Leases).is_empty());
        other.exclusive(|| other.write(&lease())).unwrap();
    }
}
