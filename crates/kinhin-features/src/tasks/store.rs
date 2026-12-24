//! What tasks keep on the disk, in the folder `tasks` of the state. `TaskStore.swift`:
//!
//! ```text
//! schedule.json            when each task ran last and runs next   (the daemon)
//! disabled.json            the tasks that are switched off
//! queue.json               the runs that wait                      (the daemon)
//! history/<task>.json      the last runs                           (who runs the task)
//! logs/<run>.log           the output of one run, with a limit
//! triggers/<id>.json       a run that `kinhin task run` asks the daemon for
//! artifacts/<task>/<run>/  the files a run left
//! store.lock               held while history or disabled.json changes
//! locks/<task>.lock        held by the run of a task that must not overlap itself
//! running/<run>.lock       held by the process that has this run
//! ```
//!
//! A file is always replaced as a whole, so others can read while one writes. The Swift engine reads and writes the same
//! files and locks. Everything here blocks: call it off the async threads.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::Clock;
use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::{self, Load, read_bounded};
use kinhin_domain::Timestamp;
use serde::Serialize;
use serde::de::DeserializeOwned;

use super::{PendingRun, RunReason, RunRecord, RunRequest, RunStatus, ScheduleState};

/// How many runs of a task are remembered.
const REMEMBERED: usize = 50;
/// What the lines in kinhin's log are about.
pub(super) const COMPONENT: &str = "tasks";

/// A file of the tasks could not be written.
#[derive(Debug, thiserror::Error)]
#[error("could not write {file}: {error}")]
pub struct StoreError {
    /// Its name.
    pub file: String,
    /// Why.
    #[source]
    pub error: kinhin_core::Error,
}

/// The files of the tasks.
#[derive(Clone)]
pub struct TaskStore {
    root: PathBuf,
    os: Arc<dyn Os>,
    clock: Arc<dyn Clock>,
    log: Log,
}

impl TaskStore {
    /// The files in `root`. Nothing is created before something is written.
    pub fn new(root: PathBuf, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        Self { root, os, clock, log }
    }

    /// Where the files that a run leaves go.
    #[must_use]
    pub fn artifacts(&self, task: &str, run: &str) -> PathBuf {
        self.root.join("artifacts").join(task).join(run)
    }

    /// The size in bytes of a file that a run left, unless it is gone. `path` is one of
    /// [`RunRecord::artifacts`].
    #[must_use]
    pub fn artifact_size(&self, run: &RunRecord, path: &str) -> Option<u64> {
        let file = self.artifacts(&run.task, &run.id).join(path);
        self.os.symlink_metadata(&file).ok().map(|info| info.size)
    }

    /// What is known of each task.
    #[must_use]
    pub fn states(&self) -> BTreeMap<String, ScheduleState> {
        self.load(&self.root.join("schedule.json")).unwrap_or_default()
    }

    /// Replaces what [`states`](Self::states) returns.
    ///
    /// # Errors
    ///
    /// When the file cannot be written.
    pub fn save_states(&self, states: &BTreeMap<String, ScheduleState>) -> Result<(), StoreError> {
        self.write(&self.root.join("schedule.json"), states)
    }

    /// The runs that wait, by task.
    #[must_use]
    pub fn waiting(&self) -> BTreeMap<String, Vec<PendingRun>> {
        self.load(&self.root.join("queue.json")).unwrap_or_default()
    }

    /// Replaces what [`waiting`](Self::waiting) returns.
    ///
    /// # Errors
    ///
    /// When the file cannot be written.
    pub fn save_waiting(&self, runs: &BTreeMap<String, Vec<PendingRun>>) -> Result<(), StoreError> {
        self.write(&self.root.join("queue.json"), runs)
    }

    /// The tasks that are switched off.
    #[must_use]
    pub fn disabled(&self) -> BTreeSet<String> {
        self.load(&self.root.join("disabled.json")).unwrap_or_default()
    }

    /// Switches a task on or off.
    ///
    /// # Errors
    ///
    /// When the file cannot be written.
    pub fn set_enabled(&self, task: &str, is_enabled: bool) -> Result<(), StoreError> {
        let _held = self.lock_store()?;
        let mut disabled = self.disabled();
        if is_enabled {
            disabled.remove(task);
        } else {
            disabled.insert(task.to_owned());
        }
        self.write(&self.root.join("disabled.json"), &disabled)
    }

    /// The remembered runs of a task, newest first.
    #[must_use]
    pub fn history(&self, task: &str) -> Vec<RunRecord> {
        let mut runs = self.oldest_first(task);
        runs.reverse();
        runs
    }

    /// The newest run of a task, or the one whose id is or starts with `id`.
    #[must_use]
    pub fn run(&self, task: &str, id: Option<&str>) -> Option<RunRecord> {
        let runs = self.history(task);
        let id = id.unwrap_or_default();
        let exact = runs.iter().find(|run| run.id == id);
        exact
            .or_else(|| runs.iter().find(|run| run.id.starts_with(id)))
            .cloned()
    }

    /// Remembers a run, or how it goes on. The oldest runs are forgotten with their logs and files.
    ///
    /// # Errors
    ///
    /// When the history cannot be written.
    pub fn record(&self, run: &RunRecord) -> Result<(), StoreError> {
        let _held = self.lock_store()?;
        let mut runs = self.oldest_first(&run.task);
        if let Some(known) = runs.iter_mut().find(|known| known.id == run.id) {
            known.clone_from(run);
        } else {
            runs.push(run.clone());
        }
        let surplus = runs.len().saturating_sub(REMEMBERED);
        for old in runs.drain(..surplus) {
            let log = self.log_file(&old.id);
            self.report(
                &format!("removing the log of run {}", old.id),
                self.os.remove_file(&log),
            );
            let artifacts = self.artifacts(&old.task, &old.id);
            let removed = self.os.remove_dir_all(&artifacts);
            self.report(&format!("removing the artifacts of run {}", old.id), removed);
        }
        self.write(&self.history_file(&run.task), &runs)
    }

    /// The lock of a task that must not overlap itself, or nothing while a run of this or another process has it.
    ///
    /// # Errors
    ///
    /// When the lock cannot be used at all.
    pub fn lock_task(&self, task: &str) -> Result<Option<FileLock>, kinhin_core::Error> {
        create_private_directory(&*self.os, &self.root.join("locks"))?;
        let file = self.root.join("locks").join(format!("{task}.lock"));
        match FileLock::acquire(&*self.os, &file, IfHeld::Fail) {
            Ok(lock) => Ok(Some(lock)),
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => Ok(None),
            Err(error) => Err(error.into()),
        }
    }

    /// Shows that a run goes on for as long as the lock is held. Take it before the run is recorded.
    ///
    /// # Errors
    ///
    /// When the lock cannot be taken.
    pub fn own_run(&self, run: &str) -> Result<FileLock, kinhin_core::Error> {
        create_private_directory(&*self.os, &self.root.join("running"))?;
        Ok(FileLock::acquire(&*self.os, &self.marker(run), IfHeld::Fail)?)
    }

    /// Removes the file of [`own_run`](Self::own_run), once the end of the run is recorded.
    pub fn disown_run(&self, run: &str) {
        let removed = self.os.remove_file(&self.marker(run));
        self.report(&format!("removing the marker of run {run}"), removed);
    }

    /// Records the runs as failed whose process ended without a word.
    ///
    /// # Errors
    ///
    /// When a history cannot be written.
    pub fn interrupt_abandoned_runs(&self, now: Timestamp) -> Result<(), StoreError> {
        for file in self.files_in("history") {
            let _held = self.lock_store()?;
            let mut runs: Vec<RunRecord> = self.load(&file).unwrap_or_default();
            let mut abandoned = Vec::new();
            for run in runs.iter_mut().filter(|run| run.status == RunStatus::Running) {
                let marker = self.marker(&run.id);
                if self.os.symlink_metadata(&marker).is_ok() && is_held(&*self.os, &marker) {
                    continue;
                }
                run.status = RunStatus::Failed;
                run.ended_at = Some(now.into());
                run.reason = Some(RunReason::Interrupted {});
                abandoned.push(run.id.clone());
            }
            if !abandoned.is_empty() {
                self.write(&file, &runs)?;
            }
            for run in abandoned {
                self.disown_run(&run);
            }
        }
        Ok(())
    }

    /// Replaces the log of a run. `text` is masked already.
    ///
    /// # Errors
    ///
    /// When the file cannot be written.
    pub fn write_log(&self, run: &str, text: &str) -> Result<(), StoreError> {
        self.put(&self.log_file(run), Ok(text.into()))
    }

    /// The log of a run, if it has one.
    #[must_use]
    pub fn read_log(&self, run: &str) -> Option<String> {
        let read = read_bounded(&*self.os, &self.log_file(run), state_file::MAX_BYTES);
        read.ok().map(|bytes| String::from_utf8_lossy(&bytes).into_owned())
    }

    /// Asks the daemon to run a task now.
    ///
    /// # Errors
    ///
    /// When the request cannot be written.
    pub fn request_run(&self, task: &str, now: Timestamp) -> Result<RunRequest, StoreError> {
        let folder = self.root.join("triggers");
        let id = random_id(&*self.os, 16).map_err(|error| failed(&folder, error.into()))?;
        let request = RunRequest {
            id,
            task: task.to_owned(),
            requested_at: now.into(),
        };
        self.write(&folder.join(format!("{}.json", request.id)), &request)?;
        Ok(request)
    }

    /// Takes what was asked for, oldest first.
    #[must_use]
    pub fn take_requests(&self) -> Vec<RunRequest> {
        let mut requests: Vec<RunRequest> = Vec::new();
        for file in self.files_in("triggers") {
            requests.extend(self.load::<RunRequest>(&file));
            // One that cannot be read is set aside already.
            self.report("removing a request to run a task", self.os.remove_file(&file));
        }
        requests.sort_by_key(|request| request.requested_at.timestamp());
        requests
    }

    fn history_file(&self, task: &str) -> PathBuf {
        self.root.join("history").join(format!("{task}.json"))
    }

    fn log_file(&self, run: &str) -> PathBuf {
        self.root.join("logs").join(format!("{run}.log"))
    }

    fn marker(&self, run: &str) -> PathBuf {
        self.root.join("running").join(format!("{run}.lock"))
    }

    fn oldest_first(&self, task: &str) -> Vec<RunRecord> {
        self.load(&self.history_file(task)).unwrap_or_default()
    }

    /// The JSON files in a folder, in the order of their names. A folder that is not there yet has none.
    fn files_in(&self, folder: &str) -> Vec<PathBuf> {
        let folder = self.root.join(folder);
        let mut names = self.os.read_dir(&folder).unwrap_or_default();
        names.sort();
        let files = names.into_iter().map(|name| folder.join(name));
        files
            .filter(|file| file.extension().is_some_and(|end| end == "json"))
            .collect()
    }

    /// Waits until no other process changes the history or the switches.
    fn lock_store(&self) -> Result<FileLock, StoreError> {
        let file = self.root.join("store.lock");
        let lock = create_private_directory(&*self.os, &self.root)
            .and_then(|()| Ok(FileLock::acquire(&*self.os, &file, IfHeld::Wait)?));
        lock.map_err(|error| failed(&file, error))
    }

    fn load<T: DeserializeOwned>(&self, file: &Path) -> Option<T> {
        let decode = |bytes: &[u8]| serde_json::from_slice(bytes);
        match state_file::load(&*self.os, file, self.clock.wall(), state_file::MAX_BYTES, decode) {
            Load::Missing => None,
            Load::Loaded(value) => Some(value),
            Load::Corrupt(corrupt) => {
                self.log.error(COMPONENT, &corrupt.to_string());
                if let Some(warning) = corrupt.not_moved {
                    self.log.warn(COMPONENT, &warning.to_string());
                }
                None
            }
        }
    }

    fn write(&self, file: &Path, value: &impl Serialize) -> Result<(), StoreError> {
        let json = serde_json::to_vec_pretty(value).map_err(io::Error::from);
        self.put(file, json.map_err(kinhin_core::Error::Os))
    }

    fn put(&self, file: &Path, bytes: Result<Vec<u8>, kinhin_core::Error>) -> Result<(), StoreError> {
        let folder = file.parent().unwrap_or(&self.root);
        let folder = create_private_directory(&*self.os, folder);
        let written = folder
            .and(bytes)
            .and_then(|bytes| write_private_file(&*self.os, &bytes, file));
        written.map_err(|error| failed(file, error))
    }

    fn report(&self, what: &str, result: io::Result<()>) {
        report(&self.log, what, result);
    }
}

/// Logs that something could not be removed. What is not there needs no removing, nor what would be in a file.
pub(super) fn report(log: &Log, what: &str, result: io::Result<()>) {
    if let Err(error) = result
        && ![io::ErrorKind::NotFound, io::ErrorKind::NotADirectory].contains(&error.kind())
    {
        log.warn(COMPONENT, &format!("{what} failed: {error}"));
    }
}

fn failed(file: &Path, error: kinhin_core::Error) -> StoreError {
    let name = file.file_name().unwrap_or(file.as_os_str());
    StoreError {
        file: name.to_string_lossy().into_owned(),
        error,
    }
}

/// `bytes` random bytes in hexadecimal digits.
pub(crate) fn random_id(os: &dyn Os, bytes: usize) -> io::Result<String> {
    let mut random = vec![0; bytes];
    os.random(&mut random)?;
    let mut id = String::new();
    for byte in random {
        // Writing to a string cannot fail.
        let _ = write!(id, "{byte:02x}");
    }
    Ok(id)
}

#[cfg(test)]
mod tests;
