//! What the task of the Task Scheduler runs: a program without a window that starts the daemon, which is one for a terminal
//! and would open one.
//!
//! It also starts a daemon again that failed, as launchd and systemd do. The Task Scheduler does not: for it a task that ran
//! has succeeded, whatever its exit code is.

use std::env::{self, consts::EXE_SUFFIX};
use std::ffi::OsString;
use std::io;
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::Duration;

use kinhin_daemon::{ServiceVariables, service_variables};

/// Between two starts, as in the unit of systemd.
const PAUSE: Duration = Duration::from_secs(5);
/// How often in a row the program may not start at all, such as while an update replaces it.
const MAX_FAILED_STARTS: u32 = 12;
/// The daemon cannot be started.
const NOT_STARTED: u8 = 1;
/// There are no settings.
const NO_SETTINGS: u8 = 2;

/// Runs the daemon of the kinhin beside this program, with the variables in the file `settings`, until it ends because
/// someone asked it to. Returns the exit code.
#[must_use]
pub fn keep_daemon(settings: Option<OsString>) -> u8 {
    let variables = settings.and_then(|path| service_variables(Path::new(&path)).ok());
    let Some(variables) = variables else {
        return NO_SETTINGS;
    };
    let this = env::current_exe().unwrap_or_default();
    let program = this.with_file_name(format!("kinhin{EXE_SUFFIX}"));
    keep_running(|| run_daemon(&program, &variables), sleep)
}

/// Does `run` again until it says that all is well.
fn keep_running(mut run: impl FnMut() -> io::Result<bool>, mut pause: impl FnMut(Duration)) -> u8 {
    let mut failed_starts = 0;
    while failed_starts < MAX_FAILED_STARTS {
        match run() {
            Ok(true) => return 0,
            Ok(false) => failed_starts = 0,
            Err(_) => failed_starts += 1,
        }
        pause(PAUSE);
    }
    NOT_STARTED
}

/// Whether the daemon ended without a failure.
fn run_daemon(program: &Path, variables: &ServiceVariables) -> io::Result<bool> {
    let mut command = Command::new(program);
    command
        .arg("daemon")
        .envs(variables)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    #[cfg(windows)]
    windows::hide(&mut command);
    let mut child = command.spawn()?;
    #[cfg(windows)]
    let _together = windows::end_together(&child);
    child.wait().map(|status| status.success())
}

#[cfg(windows)]
mod windows {
    use std::os::windows::io::AsRawHandle;
    use std::os::windows::process::CommandExt;
    use std::process::{Child, Command};

    use win32job::{ExtendedLimitInfo, Job};

    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    pub(super) fn hide(command: &mut Command) {
        command.creation_flags(CREATE_NO_WINDOW);
    }

    /// Has Windows end `daemon` when this program is ended, which is all that the Task Scheduler does. What the daemon
    /// starts is left alone, because a runner outlives it. Without this the next daemon would find the old one.
    pub(super) fn end_together(daemon: &Child) -> Option<Job> {
        let mut limits = ExtendedLimitInfo::new();
        limits.limit_kill_on_job_close().limit_silent_breakaway_ok();
        let handle = daemon.as_raw_handle().addr().cast_signed();
        let job = Job::create_with_limit_info(&limits);
        job.and_then(|job| job.assign_process(handle).map(|()| job)).ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn kept(runs: &[Option<bool>]) -> (u8, usize) {
        let (mut left, mut pauses) = (runs.iter(), 0);
        let run = || left.next().copied().flatten().ok_or(io::ErrorKind::NotFound.into());
        let code = keep_running(run, |pause| {
            assert_eq!(pause, PAUSE);
            pauses += 1;
        });
        (code, pauses)
    }

    #[test]
    fn a_daemon_that_was_asked_to_end_stays_away() {
        assert_eq!(kept(&[Some(true)]), (0, 0));
    }

    #[test]
    fn a_daemon_that_fails_is_started_again() {
        assert_eq!(kept(&[Some(false), None, Some(false), Some(true)]), (0, 3));
    }

    #[test]
    fn a_program_that_stays_away_is_not_waited_for() {
        assert_eq!(kept(&[]), (NOT_STARTED, 12));
        // Only those in a row count.
        assert_eq!(kept(&[None, Some(false)]), (NOT_STARTED, 14));
    }

    #[test]
    fn without_settings_or_a_program_nothing_runs() {
        assert_eq!(keep_daemon(None), NO_SETTINGS);
        assert_eq!(keep_daemon(Some("no such file".into())), NO_SETTINGS);
        let missing = run_daemon(Path::new("/no/such/kinhin"), &ServiceVariables::new());
        assert_eq!(missing.unwrap_err().kind(), io::ErrorKind::NotFound);
    }
}
