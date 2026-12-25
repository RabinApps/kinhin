//! The real machine, except that a test decides which call fails.

use std::ffi::OsString;
use std::fmt;
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, MutexGuard, PoisonError};

use kinhin_core::os::{DiskSpace, FileInfo, FileKind, OpenHow, Os, SystemOs, Volume};

/// A method of [`Os`] that can fail.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[allow(missing_docs, reason = "each is named after its method")]
pub enum Call {
    Open,
    Read,
    Write,
    WriteAt,
    Truncate,
    Sync,
    Rename,
    RemoveFile,
    RemoveDirAll,
    CreateDir,
    ReadDir,
    SetMode,
    SetFileMode,
    Metadata,
    SymlinkMetadata,
    FileMetadata,
    CheckExecutable,
    LockExclusive,
    TryLockExclusive,
    TryLockShared,
    DiskSpace,
    IsReadOnlyVolume,
    Volume,
    Random,
}

/// A call that was made.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Recorded {
    /// The method.
    pub call: Call,
    /// The path it was given (the first of two), if it takes one.
    pub path: Option<PathBuf>,
}

enum Action {
    Fail(io::ErrorKind),
    Run(Box<dyn FnOnce() + Send>),
}

struct Plan {
    call: Call,
    /// The only file whose calls count.
    file: Option<PathBuf>,
    /// How many calls are left until this one, which is due at 1.
    countdown: usize,
    action: Action,
}

#[derive(Default)]
struct State {
    calls: Vec<Recorded>,
    plans: Vec<Plan>,
    effective_user: Option<u32>,
    owner: Option<u32>,
    kind: Option<FileKind>,
    transfer_limit: Option<usize>,
    is_read_only: bool,
    volume: Option<Volume>,
    root: Option<PathBuf>,
}

/// The real machine with planned faults. Without any it behaves as [`SystemOs`], so what a test sees on disk is real.
#[derive(Default)]
pub struct FaultyOs {
    real: SystemOs,
    state: Mutex<State>,
}

impl fmt::Debug for FaultyOs {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FaultyOs")
            .field("calls", &self.calls())
            .finish_non_exhaustive()
    }
}

impl FaultyOs {
    /// A machine on which nothing fails yet.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Makes the `nth` `call` from now fail with `error`, without reaching the machine. 1 is the next one.
    pub fn fail(&self, call: Call, nth: usize, error: io::ErrorKind) {
        self.plan(call, None, nth, Action::Fail(error));
    }

    /// Like [`fail`](Self::fail), but only calls for `file` count, or for the temporary file next to it that is to take its
    /// place. For a program that does other things with the disk at the same time.
    pub fn fail_for(&self, file: &Path, call: Call, nth: usize, error: io::ErrorKind) {
        self.plan(call, Some(file), nth, Action::Fail(error));
    }

    /// Runs `action` just before the `nth` `call` from now, to change the disk between two steps. 1 is the next one.
    pub fn before(&self, call: Call, nth: usize, action: impl FnOnce() + Send + 'static) {
        self.plan(call, None, nth, Action::Run(Box::new(action)));
    }

    /// Like [`before`](Self::before), with the calls that count for [`fail_for`](Self::fail_for).
    pub fn before_for(&self, file: &Path, call: Call, nth: usize, action: impl FnOnce() + Send + 'static) {
        self.plan(call, Some(file), nth, Action::Run(Box::new(action)));
    }

    /// Reports `uid` as the user this process acts as.
    pub fn act_as(&self, uid: u32) {
        self.state().effective_user = Some(uid);
    }

    /// Reports `uid` as the owner of every file and directory.
    pub fn report_owner(&self, uid: u32) {
        self.state().owner = Some(uid);
    }

    /// Reports every open file as a `kind`, for the kinds that not every system can make.
    pub fn report_open_as(&self, kind: FileKind) {
        self.state().kind = Some(kind);
    }

    /// Reports every volume as read-only, as a disk image is.
    pub fn report_read_only_volumes(&self) {
        self.state().is_read_only = true;
    }

    /// Reports `volume` as the one that holds every path, for disks that no test can plug in.
    pub fn report_volume(&self, volume: Volume) {
        self.state().volume = Some(volume);
    }

    /// Lets one read or write move at most `bytes`, as a pipe or a nearly full disk does.
    pub fn limit_transfers(&self, bytes: usize) {
        self.state().transfer_limit = Some(bytes);
    }

    /// Finds every path that is not in `folder` below it, so that it stands for `/`. On a Mac, paths in it can also begin
    /// with what its folder for temporary files links to.
    pub fn serve_below(&self, folder: &Path) {
        self.state().root = Some(folder.to_owned());
    }

    /// Every call so far, failed ones included, in order.
    #[must_use]
    pub fn calls(&self) -> Vec<Recorded> {
        self.state().calls.clone()
    }

    /// How often `call` was made so far.
    #[must_use]
    pub fn count(&self, call: Call) -> usize {
        self.state()
            .calls
            .iter()
            .filter(|recorded| recorded.call == call)
            .count()
    }

    fn place(&self, path: &Path) -> PathBuf {
        let root = self.state().root.clone().filter(|root| {
            let real = root.canonicalize();
            !path.starts_with(root) && real.is_ok_and(|real| !path.starts_with(real))
        });
        root.map_or_else(
            || path.to_owned(),
            |root| root.join(path.strip_prefix("/").unwrap_or(path)),
        )
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn plan(&self, call: Call, file: Option<&Path>, countdown: usize, action: Action) {
        self.state().plans.push(Plan {
            call,
            file: file.map(Path::to_path_buf),
            countdown,
            action,
        });
    }

    /// Records the call and carries out what is planned for it.
    fn enter(&self, call: Call, path: Option<&Path>) -> io::Result<()> {
        for action in self.record(call, path) {
            match action {
                Action::Fail(error) => return Err(error.into()),
                Action::Run(action) => action(),
            }
        }
        Ok(())
    }

    /// Records the call and returns what is due, so that nothing runs while the state is locked.
    fn record(&self, call: Call, path: Option<&Path>) -> Vec<Action> {
        let mut state = self.state();
        state.calls.push(Recorded {
            call,
            path: path.map(Path::to_path_buf),
        });
        let is_about = |plan: &Plan| {
            plan.file
                .as_deref()
                .is_none_or(|file| path.is_some_and(|path| is_for(file, path)))
        };
        for plan in state
            .plans
            .iter_mut()
            .filter(|plan| plan.call == call && is_about(plan))
        {
            plan.countdown = plan.countdown.saturating_sub(1);
        }
        state
            .plans
            .extract_if(.., |plan| plan.countdown == 0)
            .map(|plan| plan.action)
            .collect()
    }

    fn with_owner(&self, info: FileInfo) -> FileInfo {
        FileInfo {
            owner: self.state().owner.unwrap_or(info.owner),
            ..info
        }
    }

    fn with_kind(&self, info: FileInfo) -> FileInfo {
        FileInfo {
            kind: self.state().kind.unwrap_or(info.kind),
            ..info
        }
    }

    fn transfer(&self, length: usize) -> usize {
        self.state().transfer_limit.map_or(length, |limit| limit.min(length))
    }
}

/// Whether `path` is `file` or the temporary file `.<name>.<something>.tmp` for it.
fn is_for(file: &Path, path: &Path) -> bool {
    let name = |path: &Path| path.file_name().map(|name| name.to_string_lossy().into_owned());
    let (Some(wanted), Some(found)) = (name(file), name(path)) else {
        return false;
    };
    let middle = found.strip_prefix(&format!(".{wanted}."));
    let is_temporary = middle.is_some_and(|rest| rest.strip_suffix(".tmp").is_some());
    path == file || (is_temporary && path.parent() == file.parent())
}

impl Os for FaultyOs {
    fn open(&self, path: &Path, how: OpenHow) -> io::Result<File> {
        self.enter(Call::Open, Some(path))
            .and_then(|()| self.real.open(&self.place(path), how))
    }

    fn read(&self, file: &File, buffer: &mut [u8]) -> io::Result<usize> {
        let length = self.transfer(buffer.len());
        self.enter(Call::Read, None)
            .and_then(|()| self.real.read(file, buffer.get_mut(..length).unwrap_or_default()))
    }

    fn write(&self, file: &File, data: &[u8]) -> io::Result<usize> {
        let length = self.transfer(data.len());
        self.enter(Call::Write, None)
            .and_then(|()| self.real.write(file, data.get(..length).unwrap_or_default()))
    }

    fn write_at(&self, file: &File, data: &[u8], offset: u64) -> io::Result<usize> {
        let length = self.transfer(data.len());
        self.enter(Call::WriteAt, None)
            .and_then(|()| self.real.write_at(file, data.get(..length).unwrap_or_default(), offset))
    }

    fn truncate(&self, file: &File, size: u64) -> io::Result<()> {
        self.enter(Call::Truncate, None)
            .and_then(|()| self.real.truncate(file, size))
    }

    fn sync(&self, file: &File) -> io::Result<()> {
        self.enter(Call::Sync, None).and_then(|()| self.real.sync(file))
    }

    fn rename(&self, from: &Path, to: &Path) -> io::Result<()> {
        self.enter(Call::Rename, Some(from))
            .and_then(|()| self.real.rename(&self.place(from), &self.place(to)))
    }

    fn remove_file(&self, path: &Path) -> io::Result<()> {
        self.enter(Call::RemoveFile, Some(path))
            .and_then(|()| self.real.remove_file(&self.place(path)))
    }

    fn remove_dir_all(&self, path: &Path) -> io::Result<()> {
        self.enter(Call::RemoveDirAll, Some(path))
            .and_then(|()| self.real.remove_dir_all(&self.place(path)))
    }

    fn create_dir(&self, path: &Path, mode: u32) -> io::Result<()> {
        self.enter(Call::CreateDir, Some(path))
            .and_then(|()| self.real.create_dir(&self.place(path), mode))
    }

    fn read_dir(&self, path: &Path) -> io::Result<Vec<OsString>> {
        self.enter(Call::ReadDir, Some(path))
            .and_then(|()| self.real.read_dir(&self.place(path)))
    }

    fn set_mode(&self, path: &Path, mode: u32) -> io::Result<()> {
        self.enter(Call::SetMode, Some(path))
            .and_then(|()| self.real.set_mode(&self.place(path), mode))
    }

    fn set_file_mode(&self, file: &File, mode: u32) -> io::Result<()> {
        self.enter(Call::SetFileMode, None)
            .and_then(|()| self.real.set_file_mode(file, mode))
    }

    fn metadata(&self, path: &Path) -> io::Result<FileInfo> {
        self.enter(Call::Metadata, Some(path))
            .and_then(|()| self.real.metadata(&self.place(path)))
            .map(|info| self.with_owner(info))
    }

    fn symlink_metadata(&self, path: &Path) -> io::Result<FileInfo> {
        self.enter(Call::SymlinkMetadata, Some(path))
            .and_then(|()| self.real.symlink_metadata(&self.place(path)))
            .map(|info| self.with_owner(info))
    }

    fn file_metadata(&self, file: &File) -> io::Result<FileInfo> {
        self.enter(Call::FileMetadata, None)
            .and_then(|()| self.real.file_metadata(file))
            .map(|info| self.with_kind(self.with_owner(info)))
    }

    fn check_executable(&self, path: &Path) -> io::Result<()> {
        self.enter(Call::CheckExecutable, Some(path))
            .and_then(|()| self.real.check_executable(&self.place(path)))
    }

    fn lock_exclusive(&self, file: &File) -> io::Result<()> {
        self.enter(Call::LockExclusive, None)
            .and_then(|()| self.real.lock_exclusive(file))
    }

    fn try_lock_exclusive(&self, file: &File) -> io::Result<()> {
        self.enter(Call::TryLockExclusive, None)
            .and_then(|()| self.real.try_lock_exclusive(file))
    }

    fn try_lock_shared(&self, file: &File) -> io::Result<()> {
        self.enter(Call::TryLockShared, None)
            .and_then(|()| self.real.try_lock_shared(file))
    }

    fn disk_space(&self, path: &Path) -> io::Result<DiskSpace> {
        self.enter(Call::DiskSpace, Some(path))
            .and_then(|()| self.real.disk_space(&self.place(path)))
    }

    fn is_read_only_volume(&self, path: &Path) -> io::Result<bool> {
        self.enter(Call::IsReadOnlyVolume, Some(path))
            .and_then(|()| self.real.is_read_only_volume(&self.place(path)))
            .map(|is_read_only| is_read_only || self.state().is_read_only)
    }

    fn volume(&self, path: &Path) -> io::Result<Volume> {
        self.enter(Call::Volume, Some(path))?;
        let reported = self.state().volume.clone();
        reported.map_or_else(|| self.real.volume(&self.place(path)), Ok)
    }

    fn random(&self, buffer: &mut [u8]) -> io::Result<()> {
        self.enter(Call::Random, None).and_then(|()| self.real.random(buffer))
    }

    fn effective_user(&self) -> u32 {
        self.state()
            .effective_user
            .unwrap_or_else(|| self.real.effective_user())
    }
}
