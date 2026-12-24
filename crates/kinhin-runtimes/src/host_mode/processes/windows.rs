//! Windows. The supervisor puts itself into a job object, which every process started from there on belongs to. The
//! object ends all of them when its last handle closes, and only the supervisor has one: so they end with it, however
//! it ends.

use std::io;
use std::mem::ManuallyDrop;
use std::process::Child;
use std::time::Duration;

use win32job::{ExtendedLimitInfo, Job};
use winsafe::co::{ERROR, PROCESS, WAIT};
use winsafe::{FILETIME, HPROCESS};

use super::{Identity, Record};

/// Its console is hidden, and a Ctrl-C in ours does not reach it.
const CREATE_NEW_PROCESS_GROUP: u32 = 0x200;
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

/// How long a process may take to be gone once it was ended.
const KILL_LIMIT_MILLIS: u32 = 10_000;

pub(in crate::host_mode) fn start_apart(command: &mut tokio::process::Command) {
    command.creation_flags(CREATE_NEW_PROCESS_GROUP | CREATE_NO_WINDOW);
}

/// The process `pid`, unless it has ended.
pub(in crate::host_mode) fn identity(pid: u32) -> io::Result<Option<Identity>> {
    with_process(
        pid,
        PROCESS::QUERY_LIMITED_INFORMATION | PROCESS::SYNCHRONIZE,
        |_, identity| identity,
    )
}

/// Runs `use_it` with the process `pid`, unless it has ended. While its handle is open its number is not used again.
fn with_process<T>(pid: u32, access: PROCESS, use_it: impl FnOnce(&HPROCESS, Identity) -> T) -> io::Result<Option<T>> {
    let process = match HPROCESS::OpenProcess(access, false, pid) {
        // There is none, or it belongs to someone else.
        Err(ERROR::INVALID_PARAMETER | ERROR::ACCESS_DENIED) => return Ok(None),
        process => process.map_err(system_error),
    };
    process.and_then(|process| {
        let times = process.GetProcessTimes().map_err(system_error);
        times.map(
            |(
                FILETIME {
                    dwLowDateTime,
                    dwHighDateTime,
                },
                ..,
            )| {
                let started = format!("{dwHighDateTime}.{dwLowDateTime}");
                let is_running = process.WaitForSingleObject(Some(0)) == Ok(WAIT::TIMEOUT);
                is_running.then(|| use_it(&process, Identity { pid, started }))
            },
        )
    })
}

fn system_error(error: ERROR) -> io::Error {
    io::Error::from_raw_os_error(error.raw().cast_signed())
}

/// Ends all processes of `records`. Nothing on Windows can be asked to end, so there is no use for a grace.
pub(in crate::host_mode) fn end(records: &[Record], _grace: Duration) -> io::Result<()> {
    records.iter().flat_map(Record::identities).try_for_each(end_process)
}

fn end_process(wanted: &Identity) -> io::Result<()> {
    let access = PROCESS::TERMINATE | PROCESS::QUERY_LIMITED_INFORMATION | PROCESS::SYNCHRONIZE;
    let end = |process: &HPROCESS, found: Identity| {
        found != *wanted || {
            // It fails for one that is ending already.
            let _ = process.TerminateProcess(1);
            process.WaitForSingleObject(Some(KILL_LIMIT_MILLIS)) == Ok(WAIT::OBJECT_0)
        }
    };
    with_process(wanted.pid, access, end).and_then(|has_ended| {
        let has_ended = has_ended.unwrap_or(true).then_some(());
        has_ended.ok_or(io::Error::from(io::ErrorKind::TimedOut))
    })
}

/// Makes this process the one that all it starts end with.
pub(in crate::host_mode) fn enter() -> io::Result<()> {
    let mut limits = ExtendedLimitInfo::new();
    limits.limit_kill_on_job_close();
    let job = Job::create_with_limit_info(&limits);
    // Never closed here: that would end this process too. The system does it when this one has ended.
    job.map(ManuallyDrop::new)
        .and_then(|job| job.assign_current_process())
        .map_err(io::Error::other)
}

/// What the runner left behind ends with this process, right after this.
#[allow(clippy::unnecessary_wraps, reason = "the same signature as on Unix")]
pub(in crate::host_mode) const fn leave() -> io::Result<()> {
    Ok(())
}

pub(in crate::host_mode) fn wait(mut runner: Child) {
    // It cannot fail for a child of ours.
    let _ = runner.wait();
}

/// The Swift engine does not run on Windows.
pub(in crate::host_mode) const fn earlier_daemon(_pid: u32) -> Option<Identity> {
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_error_of_windows_keeps_its_meaning() {
        assert_eq!(
            system_error(ERROR::ACCESS_DENIED).kind(),
            io::ErrorKind::PermissionDenied
        );
    }
}
