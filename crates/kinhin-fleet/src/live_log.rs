//! The output of the jobs that run, read from inside the instances. `GuestLogBuffer.swift`.
//!
//! Gitea and Forgejo serve no log over their API. Their runner keeps a copy of each task's log in its instance, and a
//! script there prints what is added to it.

mod pages;

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{InstanceId, RuntimeId, Timestamp};

use self::pages::Pages;
use crate::lock::lock;

/// Prints what is in the log files of the runners, and what is added to them.
///
/// A line that starts with a record separator tells which file follows. The script takes that character out of everything
/// it copies, so that a job cannot forge such a line. It runs in Bash on any Linux and on macOS, and ends by itself after
/// six hours: one that could not be stopped must not stay.
const TAIL: &str = include_str!("live_log/tail.sh");
/// The same for a stream after another one: what is in the files already is not printed again.
const TAIL_AGAIN: &str = concat!("RESUME=1\n", include_str!("live_log/tail.sh"));

/// The two for PowerShell in a Windows container, which has one runner.
const WINDOWS: &str = include_str!("live_log/tail.ps1");
const WINDOWS_AGAIN: &str = concat!("$resume = $true\n", include_str!("live_log/tail.ps1"));

/// What prints all output on `runtime`, and what prints only what is new. The machine itself runs no script: its
/// runtime takes these for `kinhin_runtimes::{HOST_OUTPUT, HOST_OUTPUT_AGAIN}`.
pub(crate) fn scripts(runtime: RuntimeId, is_windows: bool) -> (&'static str, &'static str) {
    if runtime == RuntimeId::Host {
        ("kinhin-host-output", "kinhin-host-output again")
    } else if is_windows {
        (WINDOWS, WINDOWS_AGAIN)
    } else {
        (TAIL, TAIL_AGAIN)
    }
}

/// The most bytes kept of each runner's output: twice what is shown.
const LIMIT: usize = 400_000;

/// Which output is asked for. The default is all of it.
#[derive(Clone, Copy, Debug, Default)]
pub(crate) struct Wanted {
    /// Of this runner of the instance, from 1.
    pub(crate) runner: Option<usize>,
    /// Without the files nothing was added to since then.
    pub(crate) since: Option<Timestamp>,
    /// Only of what runs now.
    pub(crate) only_current: bool,
}

/// The output of one instance. Its lock is a leaf, held to file a chunk or to copy the text.
pub(crate) struct LiveLog(Mutex<Pages>);

impl LiveLog {
    /// Another stream is about to write.
    pub(crate) fn begin_stream(&self) {
        lock(&self.0).begin_stream();
    }

    /// Files the next piece of the stream, which arrived at `now`.
    pub(crate) fn append(&self, chunk: &str, now: Timestamp, redactor: &LogRedactor) {
        lock(&self.0).append(chunk, now, redactor);
    }
}

/// The output of each instance that is watched. Its lock is a leaf, held to add, find or remove one.
#[derive(Default)]
pub(crate) struct LiveLogs(Mutex<BTreeMap<String, Arc<LiveLog>>>);

impl LiveLogs {
    /// An empty log for `id`.
    pub(crate) fn open(&self, id: &InstanceId) -> Arc<LiveLog> {
        let log = Arc::new(LiveLog(Mutex::new(Pages::new(LIMIT))));
        lock(&self.0).insert(id.to_string(), Arc::clone(&log));
        log
    }

    /// Drops the log of `id`, if it has one.
    pub(crate) fn forget(&self, id: &InstanceId) {
        lock(&self.0).remove(id.as_str());
    }

    /// The output of the instance `id` so far; `None` when there is none.
    pub(crate) fn read(&self, id: &str, wanted: Wanted, redactor: &LogRedactor) -> Option<String> {
        let log = lock(&self.0).get(id).cloned()?;
        let text = lock(&log.0).text(wanted, redactor);
        (!text.is_empty()).then_some(text)
    }
}
