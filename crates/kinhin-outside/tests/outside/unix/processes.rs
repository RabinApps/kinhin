//! Processes that the tests start themselves, and nobody else's.

use std::io::{BufRead as _, BufReader};
use std::os::unix::process::CommandExt as _;
use std::process::{Child, Command, Stdio};
use std::time::Duration;

use kinhin_outside::process_table::ProcessIdentity;
use kinhin_outside::unix::processes::{begin_session, children, end_session, ends_within, is_alive, read, send, table};
use rustix::process::Signal;

/// Set for the process that begins a session and becomes a shell with this script.
const SCRIPT: &str = "KINHIN_TEST_SCRIPT";

/// Ends with the test, whatever becomes of that.
pub(crate) struct Started(Child);

impl Started {
    /// `sh -c script`, which says a line once it has done all it does at first.
    pub(crate) fn new(script: &str) -> Self {
        let mut command = Command::new(std::env::current_exe().unwrap());
        let child = command
            .args(["unix::processes::a_shell_in_a_session", "--exact", "--nocapture"])
            .env(SCRIPT, script)
            .stdout(Stdio::piped())
            .stdin(Stdio::piped());
        let mut child = child.spawn().unwrap();
        // The test says a few lines itself before it becomes the shell.
        let mut lines = BufReader::new(child.stdout.as_mut().unwrap()).lines();
        assert!(lines.any(|line| line.unwrap().ends_with("ready")));
        Self(child)
    }

    pub(crate) fn identity(&self) -> ProcessIdentity {
        read(i32::try_from(self.0.id()).unwrap()).unwrap().identity
    }
}

impl Drop for Started {
    fn drop(&mut self) {
        // Its session is its own.
        let own = i32::try_from(self.0.id()).unwrap();
        for process in table().iter().filter(|process| process.session == own) {
            send(&process.identity, Signal::KILL);
        }
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

#[tokio::test]
async fn a_process_is_one_of_this_users_and_alive() {
    let own = read(i32::try_from(std::process::id()).unwrap()).unwrap().identity;
    assert!(is_alive(&own));
    assert!(!ends_within(&own, Duration::from_millis(20)).await);
    assert!(table().iter().any(|process| process.identity == own));
    let other = ProcessIdentity {
        start_seconds: own.start_seconds + 1,
        ..own
    };
    // Not the process that had this number before, so nothing reaches this one.
    assert!(!is_alive(&other));
    send(&other, Signal::KILL);
    assert_eq!(read(-1), None);
}

#[tokio::test]
async fn what_a_helper_started_ends_with_it() {
    // It leads a session. One of its children does not listen to TERM.
    let started =
        Started::new("sleep 1000 & (trap '' TERM; echo ready; while :; do sleep 1000; done) & wait; read line");
    let leader = started.identity();
    let of_leader = children(&leader);
    assert_eq!(of_leader.len(), 2);
    end_session(&leader).await;
    assert!(is_alive(&leader));
    assert!(!of_leader.iter().any(is_alive));
    // Another process with its number has a session of its own.
    let other = ProcessIdentity {
        start_seconds: leader.start_seconds - 1,
        ..leader
    };
    end_session(&other).await;
    assert!(is_alive(&leader));
    assert!(children(&other).is_empty());
}

/// Not a test of its own: [`Started`] runs this program again, because a Mac has no `setsid`.
#[test]
fn a_shell_in_a_session() {
    if let Some(script) = std::env::var_os(SCRIPT) {
        begin_session();
        let failed = Command::new("sh").arg("-c").arg(script).env_remove(SCRIPT).exec();
        panic!("{failed}");
    }
}
