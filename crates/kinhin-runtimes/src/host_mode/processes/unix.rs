//! macOS and Linux. The supervisor leads a session of its own. What a job starts stays in it, or is a child of what is,
//! and on Linux an orphan becomes the supervisor's child again. A program of a job that leaves the session and whose
//! parents are gone gets away on macOS, as one that detaches itself does in Swift.

#[cfg(target_os = "linux")]
#[path = "linux.rs"]
mod table;
#[cfg(target_os = "macos")]
#[path = "macos.rs"]
mod table;

use std::collections::BTreeSet;
use std::io;
use std::process::Child;
use std::thread::sleep;
use std::time::{Duration, Instant};

use rustix::process::{Pid, Signal, WaitOptions, kill_process, setsid, waitpid};

use super::{Identity, Record};

/// Between two looks at processes that are ending.
const POLL: Duration = Duration::from_millis(50);
/// How long processes may take to be gone once they were killed.
const KILL_LIMIT: Duration = Duration::from_secs(10);
/// How long a supervisor may take to end by itself once nothing is left that it looks after.
const LEADER_LIMIT: Duration = Duration::from_secs(3);

/// One line of the system's process table.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Process {
    identity: Identity,
    parent: u32,
    /// The number of the process that made the session. No other process gets it while the session has members.
    session: u32,
    /// It has ended, and its parent has not asked how yet.
    is_zombie: bool,
}

/// The supervisor makes its own session: it could not if it led a group here already.
pub(in crate::host_mode) const fn start_apart(_command: &mut tokio::process::Command) {}

/// The process `pid`, unless it has ended.
pub(in crate::host_mode) fn identity(pid: u32) -> io::Result<Option<Identity>> {
    table::read().map(|table| {
        let mut living = table.into_iter().filter(|process| !process.is_zombie);
        let found = living.find(|process| process.identity.pid == pid);
        found.map(|process| process.identity)
    })
}

/// Asks the runners of `records` to end, which cancels their jobs, and after `grace` ends all that is left.
pub(in crate::host_mode) fn end(records: &[Record], grace: Duration) -> io::Result<()> {
    let mut tree = Tree {
        known: records.iter().flat_map(Record::identities).cloned().collect(),
        leaders: records
            .iter()
            .filter_map(|record| Some(record.supervisor.as_ref()?.pid))
            .collect(),
    };
    let limit = Instant::now() + grace;
    // The last look, below, tells when the table cannot be read.
    let mut runners = |signal: Option<Signal>| {
        let mut living = tree.living(None).unwrap_or_default();
        living.retain(|process| {
            records
                .iter()
                .any(|record| record.runner.as_ref() == Some(&process.identity))
        });
        for (runner, signal) in living.iter().zip(signal.into_iter().cycle()) {
            send(&runner.identity, signal);
        }
        !living.is_empty()
    };
    let mut wait = runners(Some(Signal::TERM));
    while wait && Instant::now() < limit {
        sleep(POLL);
        wait = runners(None);
    }
    tree.kill(None, KILL_LIMIT)
}

/// Processes, with everything they started.
struct Tree {
    known: BTreeSet<Identity>,
    /// The supervisors, whose sessions hold nothing else.
    leaders: BTreeSet<u32>,
}

impl Tree {
    /// Those of the tree that run, without `spared`. Remembers them all: one whose parent ends still belongs to it.
    fn living(&mut self, spared: Option<u32>) -> io::Result<Vec<Process>> {
        table::read().map(|mut table| {
            loop {
                let known: Vec<_> = table
                    .iter()
                    .filter(|process| self.known.contains(&process.identity))
                    .collect();
                let parents: BTreeSet<u32> = known.iter().map(|process| process.identity.pid).collect();
                // The number of an ended supervisor can belong to a new session. A member we know tells that it does
                // not.
                let mut sessions: BTreeSet<u32> = known.iter().map(|process| process.session).collect();
                sessions.retain(|session| self.leaders.contains(session));
                let is_member =
                    |process: &&Process| parents.contains(&process.parent) || sessions.contains(&process.session);
                let before = self.known.len();
                let members = table.iter().filter(is_member);
                self.known.extend(members.map(|process| process.identity.clone()));
                if self.known.len() == before {
                    break;
                }
            }
            table.retain(|process| {
                let is_known = self.known.contains(&process.identity);
                is_known && !process.is_zombie && Some(process.identity.pid) != spared
            });
            table
        })
    }

    /// Kills the tree except `spared`, again and again, because it can grow meanwhile. A supervisor comes last, if
    /// it does not end by itself then: without it nobody could tell the members of its session any more.
    fn kill(&mut self, spared: Option<u32>, limit: Duration) -> io::Result<()> {
        let limit = Instant::now() + limit;
        let mut alone_until = None;
        loop {
            let living = match self.living(spared) {
                Ok(living) if !living.is_empty() && Instant::now() < limit => living,
                last => return last.and_then(|living| require_none(&living)),
            };
            let (leaders, others): (Vec<_>, Vec<_>) = living
                .iter()
                .partition(|process| self.leaders.contains(&process.identity.pid));
            let until = *alone_until.get_or_insert_with(|| Instant::now() + LEADER_LIMIT);
            let next = if !others.is_empty() {
                alone_until = None;
                others
            } else if Instant::now() < until {
                Vec::new()
            } else {
                leaders
            };
            for process in next {
                send(&process.identity, Signal::KILL);
            }
            sleep(POLL);
        }
    }
}

fn require_none(living: &[Process]) -> io::Result<()> {
    if living.is_empty() {
        return Ok(());
    }
    let pids: Vec<_> = living.iter().map(|process| process.identity.pid.to_string()).collect();
    let pids = pids.join(", ");
    Err(io::Error::other(format!("these processes cannot be ended: {pids}")))
}

/// Sends `signal` to a process that was just seen alive.
fn send(process: &Identity, signal: Signal) {
    let pid = i32::try_from(process.pid).ok().and_then(Pid::from_raw);
    // It fails for one that has just ended, and for one of another user, which is then reported as still there.
    let _ = pid.map(|pid| kill_process(pid, signal));
}

/// Makes this process the one that all it starts belong to.
pub(in crate::host_mode) fn enter() -> io::Result<()> {
    table::adopt_orphans();
    setsid().map(drop).map_err(io::Error::from)
}

/// Ends what the runner left behind.
pub(in crate::host_mode) fn leave() -> io::Result<()> {
    let own = std::process::id();
    identity(own).and_then(|identity| {
        let mut tree = Tree {
            known: identity.into_iter().collect(),
            leaders: BTreeSet::from([own]),
        };
        tree.kill(Some(own), KILL_LIMIT)
    })
}

/// Waits until `runner` has ended, and meanwhile for every orphan, which would stay in the process table otherwise.
#[allow(
    clippy::needless_pass_by_value,
    reason = "afterwards its number can be that of another process"
)]
pub(in crate::host_mode) fn wait(runner: Child) {
    let runner = i32::try_from(runner.id()).ok();
    let is_other = |ended: Option<Pid>| ended.is_some_and(|pid| Some(pid.as_raw_nonzero().get()) != runner);
    let next = || {
        let ended = rustix::io::retry_on_intr(|| waitpid(None, WaitOptions::empty()));
        // Without a child left there is an error.
        ended.ok().flatten().map(|(pid, _)| pid)
    };
    let _ = std::iter::repeat_with(next).find(|ended| !is_other(*ended));
}

/// The runner `pid` that the Swift engine started, which wrote down no more than its number. As there, its command has
/// to be that of a runner.
pub(in crate::host_mode) fn earlier_daemon(pid: u32) -> Option<Identity> {
    let is_runner = |command: &str| {
        let arguments = command.split_once("gitea-runner").map(|(_, arguments)| arguments);
        arguments.is_some_and(|arguments| arguments.contains(" daemon"))
    };
    let command = table::command(pid).filter(|command| is_runner(command));
    command.and_then(|_| identity(pid).ok().flatten())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn processes_that_stay_are_named() {
        let process = |pid| Process {
            identity: Identity {
                pid,
                started: String::new(),
            },
            parent: 1,
            session: 1,
            is_zombie: false,
        };
        assert!(require_none(&[]).is_ok());
        let error = require_none(&[process(7), process(9)]).unwrap_err();
        assert_eq!(error.to_string(), "these processes cannot be ended: 7, 9");
    }
}
