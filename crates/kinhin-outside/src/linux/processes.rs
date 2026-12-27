//! This user's processes as `/proc` tells them, and how the runner's sandbox ends. `OutsideRunnerProcess` and
//! `OutsideRunnerReaper`.
//!
//! The kernel gives the number of a process that ended to another one. So a signal goes through a descriptor of the
//! process, opened before its start is compared: it cannot reach another one.

use std::fs;
use std::os::unix::fs::MetadataExt as _;
use std::path::Path;
use std::time::Duration;

use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use rustix::process::{Pid, PidfdFlags, Signal, geteuid, pidfd_open, pidfd_send_signal};
use tokio::time::{Instant, sleep};

use crate::Error;
use crate::layout::Layout;
use crate::process_table::{ProcessIdentity, ProcessStat};
use crate::unix::processes::{LOOK_PAUSE, children, ends_within, is_alive};

/// How long a killed sandbox may take to be gone.
const REAP_TIME: Duration = Duration::from_secs(5);

/// What the system says about the process with the number `pid`, if it is a live one of this user's.
#[must_use]
pub fn read(pid: i32) -> Option<ProcessStat> {
    let folder = format!("/proc/{pid}");
    let is_own = fs::metadata(&folder).is_ok_and(|info| info.uid() == geteuid().as_raw());
    // Ended meanwhile: nothing left to read. Its name is its own to choose, and need not be text.
    let line = fs::read(format!("{folder}/stat")).ok().filter(|_| is_own);
    line.and_then(|line| ProcessStat::parse(pid, &String::from_utf8_lossy(&line)))
}

/// This user's live processes.
#[must_use]
pub fn table() -> Vec<ProcessStat> {
    // Unreadable: no process is known.
    let entries = fs::read_dir("/proc").into_iter().flatten().flatten();
    let numbers = entries.filter_map(|entry| entry.file_name().to_str().and_then(|name| name.parse().ok()));
    numbers.filter_map(read).collect()
}

/// Sends `signal` to `process`, and to no other one that has its number by now.
pub fn send(process: &ProcessIdentity, signal: Signal) {
    let opened = Pid::from_raw(process.pid).and_then(|pid| pidfd_open(pid, PidfdFlags::empty()).ok());
    if let Some(opened) = opened.filter(|_| is_alive(process)) {
        // It ended by itself in between.
        let _ = pidfd_send_signal(opened, signal);
    }
}

/// Notes the first process of the runner's sandbox. When that one ends, the kernel ends every other process in it, also
/// one that left the helper's session.
///
/// # Errors
/// The note cannot be written: nobody could end the sandbox then.
pub fn note_sandbox(os: &dyn Os, layout: &Layout, sandbox: &ProcessIdentity) -> Result<(), Error> {
    // Three numbers always become JSON.
    let text = serde_json::to_vec(sandbox).unwrap_or_default();
    write_private_file(os, &text, Path::new(&layout.sandbox_process())).map_err(Error::from)
}

/// The first child of `bubblewrap`, which makes it soon after its start; `None` when it ended or made none in `wait`.
pub async fn sandbox_of(bubblewrap: &ProcessIdentity, wait: Duration) -> Option<ProcessIdentity> {
    let deadline = Instant::now() + wait;
    while is_alive(bubblewrap) && Instant::now() < deadline {
        if let Some(first) = children(bubblewrap).first() {
            return Some(*first);
        }
        sleep(LOOK_PAUSE).await;
    }
    None
}

/// Ends the sandbox that was noted, whatever became of its helper, and forgets it.
///
/// # Errors
/// It does not end, and stays noted.
pub async fn end_sandbox(layout: &Layout) -> Result<(), Error> {
    let note = layout.sandbox_process();
    // Missing or half written: no sandbox was started, or its helper died before that.
    let noted = fs::read(&note).ok().and_then(|text| serde_json::from_slice(&text).ok());
    let has_ended = match noted {
        Some(sandbox) => {
            send(&sandbox, Signal::KILL);
            ends_within(&sandbox, REAP_TIME).await
        }
        None => true,
    };
    // It is only a note of what is gone.
    let _ = has_ended.then(|| fs::remove_file(note));
    let why = "the runner's sandbox did not end; it is still noted";
    has_ended.then_some(()).ok_or(Error::Step(why.to_owned()))
}
