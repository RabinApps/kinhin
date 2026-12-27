//! This user's processes as `ps` tells them: only a program of the system can list them without unsafe code.

use std::process::{Command, Stdio};

use jiff::civil::DateTime;
use jiff::fmt::strtime;
use jiff::tz::TimeZone;
use rustix::process::{Pid, Signal, geteuid, getsid, kill_process};

use crate::process_table::{ProcessIdentity, ProcessStat};

const PS: &str = "/bin/ps";
const FIELDS: &str = "pid=,ppid=,uid=,stat=,lstart=";

/// What the system says about the process with the number `pid`, if it is a live one of this user's.
#[must_use]
pub fn read(pid: i32) -> Option<ProcessStat> {
    let found = list(PS, &["-p", &pid.to_string(), "-o", FIELDS]);
    found.into_iter().find(|process| process.identity.pid == pid)
}

/// This user's live processes, without the `ps` that lists them.
#[must_use]
pub fn table() -> Vec<ProcessStat> {
    list(PS, &["-A", "-o", FIELDS])
}

/// Sends `signal` to `process`, unless another one has its number by now.
pub fn send(process: &ProcessIdentity, signal: Signal) {
    let is_same = read(process.pid).is_some_and(|found| found.identity.is(process));
    if let Some(pid) = Pid::from_raw(process.pid).filter(|_| is_same) {
        // It ended by itself in between.
        let _ = kill_process(pid, signal);
    }
}

/// What `program` prints about processes. Unreadable: no process is known.
fn list(program: &str, arguments: &[&str]) -> Vec<ProcessStat> {
    let mut command = Command::new(program);
    // The names of days and the time zone would change with the user's settings.
    command.args(arguments).env("LC_ALL", "C").env("TZ", "UTC0");
    command
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    let listed = command.spawn().and_then(|child| {
        let own = child.id();
        child.wait_with_output().map(|output| (own, output.stdout))
    });
    let (own, lines) = listed.unwrap_or_default();
    let lines = String::from_utf8_lossy(&lines);
    let user = geteuid().as_raw();
    let found = lines.lines().filter_map(|line| parse(line, user));
    found
        .filter(|process| u32::try_from(process.identity.pid) != Ok(own))
        .collect()
}

/// Reads `PID PARENT USER STATE Thu Dec 24 12:00:00 2026`. `None` for a process of another user, one that has ended and only
/// waits to be collected, and a line that does not read so.
fn parse(line: &str, user: u32) -> Option<ProcessStat> {
    let mut words = line.split_whitespace();
    let mut number = || words.next()?.parse::<i32>().ok();
    let (pid, parent) = (number()?, number()?);
    let owner = words.next()?.parse::<u32>().ok()?;
    let state = words.next()?;
    let started = words.collect::<Vec<_>>().join(" ");
    let start_seconds = seconds(&started).filter(|_| owner == user && !state.starts_with('Z'))?;
    Some(ProcessStat {
        identity: ProcessIdentity {
            pid,
            start_seconds,
            start_microseconds: 0,
        },
        parent,
        session: session(pid),
    })
}

/// The seconds between 1970 and `started` in UTC.
fn seconds(started: &str) -> Option<u64> {
    let started = strtime::parse("%a %b %d %H:%M:%S %Y", started).and_then(|time| time.to_datetime());
    let started = started
        .and_then(|time: DateTime| TimeZone::UTC.to_timestamp(time))
        .ok()?;
    u64::try_from(started.as_second()).ok()
}

/// The session of the process `pid`; 0, which is nobody's, when it has just ended.
fn session(pid: i32) -> i32 {
    let session = Pid::from_raw(pid).and_then(|pid| getsid(Some(pid)).ok());
    session.map_or(0, |session| session.as_raw_nonzero().get())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_line_is_one_process_of_this_user() {
        let started = "Thu Dec 24 12:00:00 2026";
        let process = parse(&format!("  4000000 7 501 Ss+  {started}  "), 501).unwrap();
        let expected = ProcessStat {
            identity: ProcessIdentity {
                pid: 4_000_000,
                start_seconds: 1_798_113_600,
                start_microseconds: 0,
            },
            parent: 7,
            session: 0,
        };
        assert_eq!(process, expected);
        for line in [
            &format!("42 7 502 S {started}"),
            &format!("42 7 501 Z {started}"),
            "",
            "x 7 501 S",
            "42",
            "42 7",
            "42 7 x",
            "42 7 501",
            "42 7 501 S",
            "42 7 501 S soon",
            "42 7 501 S Thu Jan 1 00:00:00 1960",
        ] {
            assert_eq!(parse(line, 501), None, "{line}");
        }
    }

    #[test]
    fn without_ps_no_process_is_known() {
        assert_eq!(list("/no/such/ps", &[]), []);
    }
}
