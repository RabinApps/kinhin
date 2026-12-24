//! A runner outside its containers with the real bubblewrap, Landlock, `fuse2fs` and Docker, and stand-ins for
//! Bitbucket's server and runner. `scripts/rust/outside-test.sh` prepares this machine, runs this and removes
//! everything. Without it nothing here runs. This is a trial of normal operation, with a crash. It attacks nothing.
#![cfg(test)]
#![cfg(target_os = "linux")]

mod machine;
mod server;

use std::time::Duration;

use kinhin_daemon::Outside as _;
use kinhin_domain::InstanceState;
use machine::{DISK_GB, Machine, eventually};

/// Asks the runtime what the runner logged about its steps: `kinhin_runtimes::HOST_GUEST_JOBS`.
const HOST_GUEST_JOBS: &str = "kinhin-host-guest-jobs";
/// What a step finds of the runner's folders.
const FOLDER: &str = "/Volumes/My\\ Shared\\ Files/build";
/// Longer than a step here takes.
const STEP_TIME: Duration = Duration::from_mins(2);

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn steps_run_in_containers_of_their_own() {
    let machine = Machine::new("steps").await;
    assert_eq!(machine.outside().outside_lacks().await, None);
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Running);
    assert!(runtime.keeps_runner_outside(&id));
    assert_eq!(machine.containers(), [""; 0], "between two steps there is no container");

    // The disk is the one that docker.disk_gb asks for.
    let script = format!("uname -s; id -u; df -k --output=size {FOLDER} | tail -n 1; echo to-stderr >&2; exit 3");
    let (code, output) = machine.server.step(&script, STEP_TIME).await;
    eprintln!("outside test: a step that fails: {code} {output:?}");
    assert_eq!(code, 3, "{output}\n{}", machine.logs(&id));
    // The two streams arrive in any order.
    let mut lines: Vec<_> = output.lines().map(str::trim).collect();
    lines.sort_unstable();
    let ["0", size, "Linux", "to-stderr"] = lines[..] else {
        panic!("{output}");
    };
    let (size, wanted): (u64, _) = (size.parse().unwrap(), u64::from(DISK_GB) * 1024 * 1024);
    assert!((wanted * 8 / 10..=wanted).contains(&size), "{size} KB of {wanted}");

    // The daemon starts again: it finds the runner, which went on.
    let later = machine.runtime();
    assert_eq!(later.existing_instance_ids().await.unwrap(), std::slice::from_ref(&id));
    assert_eq!(later.state(&id).await.unwrap(), InstanceState::Running);

    // A runner that takes another step before it is replaced. The sandbox mounts each of its folders onto itself, so it
    // cannot make them anew, and the helper takes the same folder for the one with the files of the step before. The
    // Swift engine does the same. See "What is left of package 6" in docs/plans/rust-flutter/isolation-parity.md.
    let (code, output) = machine.server.step("echo again", STEP_TIME).await;
    eprintln!("outside test: a second step of the same runner: {code} {output:?}");
    assert_eq!((code, output.contains("kinhin refuses this")), (1, true));
    assert!(machine.logs(&id).contains("folder of the one before"));

    let log = machine.exec(&later, &id, HOST_GUEST_JOBS).await;
    eprintln!("outside test: what the runner logged:\n{log}");
    assert_eq!(log.matches("Completing step with result ").count(), 2);

    later.teardown(&id).await.unwrap();
    assert_eq!(later.existing_instance_ids().await.unwrap(), []);
    machine.assert_nothing_is_left();
}

/// A step that writes more than its disk holds fails, and this machine loses no more than that.
#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_full_disk_fails_the_step() {
    let machine = Machine::new("full").await;
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    let script = format!("cd {FOLDER} && head -c 3000000000 /dev/zero > large");
    let (code, output) = machine.server.step(&script, STEP_TIME).await;
    eprintln!("outside test: a full disk: {code} {output:?}");
    assert_ne!(code, 0);
    assert!(output.contains("(docker.disk_gb)"), "{output}\n{}", machine.logs(&id));
    runtime.teardown(&id).await.unwrap();
    machine.assert_nothing_is_left();
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_crash_leaves_nothing_behind() {
    let machine = Machine::new("crash").await;
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    machine.server.give("sleep 600");
    eventually("the container of the step", || !machine.containers().is_empty()).await;
    machine.kill_helper(&id);
    eventually("the end of the helper", || !machine.is_helper_alive(&id)).await;
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Stopped);
    eprintln!(
        "outside test: after the crash: {:?} {:?}",
        machine.containers(),
        machine.mounts()
    );

    // As a daemon that starts after the crash does.
    let later = machine.runtime();
    assert_eq!(later.existing_instance_ids().await.unwrap(), std::slice::from_ref(&id));
    later.teardown(&id).await.unwrap();
    machine.assert_nothing_is_left();
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_runner_that_ends_by_itself_is_seen() {
    let machine = Machine::new("ends").await;
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    machine.server.give("end");
    eventually("the end of the helper", || !machine.is_helper_alive(&id)).await;
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Stopped);
    assert_eq!(machine.mounts(), [""; 0], "the helper removes its disk");
    runtime.teardown(&id).await.unwrap();
    machine.assert_nothing_is_left();
}
