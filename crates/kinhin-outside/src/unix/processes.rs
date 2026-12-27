//! This user's processes, and how what a helper started ends. `OutsideRunnerProcess`.
//!
//! The kernel gives the number of a process that ended to another one, so a process is its number and its start.

use std::time::Duration;

use rustix::process::{Signal, setsid};
use tokio::time::{Instant, sleep};

#[cfg(target_os = "linux")]
use crate::linux::processes as system;
#[cfg(not(target_os = "linux"))]
use crate::mac::processes as system;
use crate::process_table::{ProcessIdentity, ProcessStat};

pub use system::{read, send, table};

/// How often what is left of a session is told to end, and after how many times it is killed.
const ROUNDS: u32 = 50;
const POLITE_ROUNDS: u32 = 10;
const ROUND_PAUSE: Duration = Duration::from_millis(200);
/// How often a process is looked at. Elsewhere than on Linux each look starts a program.
pub(crate) const LOOK_PAUSE: Duration = Duration::from_millis(if cfg!(target_os = "linux") { 10 } else { 100 });

/// Whether `process` still runs.
#[must_use]
pub fn is_alive(process: &ProcessIdentity) -> bool {
    read(process.pid).is_some_and(|found| found.identity.is(process))
}

/// The live children of `parent`; none when it has ended.
#[must_use]
pub fn children(parent: &ProcessIdentity) -> Vec<ProcessIdentity> {
    let all = table();
    // Asked after the table was read: while it lives, its number was its own throughout.
    let known = all.iter().filter(|_| is_alive(parent));
    let own = known.filter(|process| process.is_child_of(parent));
    own.map(|process| process.identity).collect()
}

/// The live processes of the session that `leader` began, itself left out. None when its number belongs to another
/// process: the kernel does that only once the session has no member left.
fn session(leader: &ProcessIdentity) -> Vec<ProcessIdentity> {
    if read(leader.pid).is_some_and(|found| !found.identity.is(leader)) {
        return Vec::new();
    }
    let own = std::process::id();
    let is_member = |process: &ProcessStat| {
        let pid = process.identity.pid;
        process.session == leader.pid && pid != leader.pid && u32::try_from(pid) != Ok(own)
    };
    let members = table().into_iter().filter(is_member);
    members.map(|process| process.identity).collect()
}

/// Begins a session of this process's own, so that nothing that ends those of whoever started it reaches it, and so that
/// [`end_session`] knows its children.
pub fn begin_session() {
    // A process that a shell with job control started leads its group, and has to do without. systemd's lead a session.
    let _ = setsid();
}

/// Ends everything that `leader`, a helper, started and that is still there. Repeats, because a process can start another
/// one while it is being ended.
pub async fn end_session(leader: &ProcessIdentity) {
    for round in 0..ROUNDS {
        let members = session(leader);
        if members.is_empty() {
            return;
        }
        let signal = if round < POLITE_ROUNDS {
            Signal::TERM
        } else {
            Signal::KILL
        };
        for member in &members {
            send(member, signal);
        }
        sleep(ROUND_PAUSE).await;
    }
}

/// Whether `process` ends before `wait` is over.
pub async fn ends_within(process: &ProcessIdentity, wait: Duration) -> bool {
    let deadline = Instant::now() + wait;
    while is_alive(process) && Instant::now() < deadline {
        sleep(LOOK_PAUSE).await;
    }
    !is_alive(process)
}
