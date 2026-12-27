//! Processes that the tests start themselves, and nobody else's.

use std::process::{Child, Command, Stdio};
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_outside::linux::processes::{
    children, end_sandbox, end_session, ends_within, is_alive, note_sandbox, read, sandbox_of, send, table,
};
use kinhin_outside::process_table::ProcessIdentity;
use rustix::process::Signal;

use crate::unix::scratch;

/// Ends with the test, whatever becomes of that.
struct Started(Child);

impl Started {
    /// `sh -c script`, which says a line once it has done all it does at first.
    fn new(script: &str) -> Self {
        let mut command = Command::new("setsid");
        let child = command
            .args(["sh", "-c", script])
            .stdout(Stdio::piped())
            .stdin(Stdio::piped());
        let mut child = child.spawn().unwrap();
        let mut line = String::new();
        std::io::BufRead::read_line(&mut std::io::BufReader::new(child.stdout.as_mut().unwrap()), &mut line).unwrap();
        assert_eq!(line, "ready\n");
        Self(child)
    }

    fn identity(&self) -> ProcessIdentity {
        read(i32::try_from(self.0.id()).unwrap()).unwrap().identity
    }
}

impl Drop for Started {
    fn drop(&mut self) {
        // Its session is its own.
        let _ = Command::new("pkill")
            .args(["-KILL", "-s", &self.0.id().to_string()])
            .status();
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

#[tokio::test]
async fn the_sandbox_that_was_noted_ends() {
    let (_folder, layout) = scratch();
    // None was started.
    end_sandbox(&layout).await.unwrap();
    let started = Started::new("sleep 1000 & echo ready; wait");
    let bubblewrap = started.identity();
    let sandbox = sandbox_of(&bubblewrap, Duration::from_secs(10)).await.unwrap();
    note_sandbox(&SystemOs, &layout, &sandbox).unwrap();
    end_sandbox(&layout).await.unwrap();
    assert!(!is_alive(&sandbox));
    assert!(!std::path::Path::new(&layout.sandbox_process()).exists());

    let alone = Started::new("echo ready; read line");
    assert_eq!(sandbox_of(&alone.identity(), Duration::from_millis(30)).await, None);
    // Nobody could end one that is not noted.
    std::fs::remove_dir_all(layout.root()).unwrap();
    note_sandbox(&SystemOs, &layout, &sandbox).unwrap_err();
}
