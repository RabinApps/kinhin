//! Whether a process is there.

#[cfg(unix)]
pub(super) fn exists(pid: u32) -> bool {
    use rustix::io::Errno;
    use rustix::process::{Pid, test_kill_process};

    let pid = i32::try_from(pid).ok().and_then(Pid::from_raw);
    // One of another user cannot be signalled, but is there.
    pid.is_some_and(|pid| test_kill_process(pid) != Err(Errno::SRCH))
}

#[cfg(windows)]
pub(super) fn exists(pid: u32) -> bool {
    use winsafe::HPROCESS;
    use winsafe::co::{ERROR, PROCESS, WAIT};

    let access = PROCESS::QUERY_LIMITED_INFORMATION | PROCESS::SYNCHRONIZE;
    HPROCESS::OpenProcess(access, false, pid).map_or_else(
        // One of another user cannot be opened, but is there.
        |error| error != ERROR::INVALID_PARAMETER,
        // One that has ended stays for as long as someone looks at it.
        |process| process.WaitForSingleObject(Some(0)) == Ok(WAIT::TIMEOUT),
    )
}
