//! A runner outside its containers with the real bubblewrap, Landlock, `fuse2fs` and Docker, and stand-ins for
//! Bitbucket's server and runner. `scripts/rust/outside-test.sh` prepares this machine, runs this and removes
//! everything. Without it nothing here runs. The tests here are a trial of normal operation, with a crash; the attacks are in
//! `hostile`.
#![cfg(test)]
#![cfg(target_os = "linux")]

mod hostile;
mod machine;
mod server;

use std::time::{Duration, Instant};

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
    assert_eq!(
        machine
            .outside()
            .outside_lacks(&[kinhin_domain::RuntimeId::Docker].into(), None)
            .await,
        std::collections::BTreeSet::new()
    );
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Running);
    assert!(runtime.keeps_runner_outside(&id));
    let group = machine.group_of_helper(&id);
    eprintln!("outside test: the helper is in the control group {group}");
    let is_unit = group.ends_with(&format!("/kinhin-outside-{id}.service"));
    assert_eq!(is_unit, Machine::has_systemd());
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

    // The next step is there while the runner of the last one ends.
    let (code, output) = machine.server.step("echo again", STEP_TIME).await;
    eprintln!("outside test: a second step: {code} {output:?}");
    assert_eq!((code, output.trim()), (0, "again"), "{}", machine.logs(&id));

    let log = machine.exec(&later, &id, HOST_GUEST_JOBS).await;
    eprintln!("outside test: what the runner logged:\n{log}");
    assert_eq!(
        log.matches("Completing step with result ").count(),
        2,
        "{}",
        machine.logs(&id)
    );

    later.teardown(&id).await.unwrap();
    assert_eq!(later.existing_instance_ids().await.unwrap(), []);
    machine.assert_nothing_is_left();
}

/// Prints what a step finds that the one before could have left, and leaves some of each for the next one.
const LOOK_AND_LEAVE: &str = "\
shares='/Volumes/My Shared Files'
echo files: $(find \"$shares\" /tmp /root -name mine | wc -l)
echo processes: $(pgrep -x -f 'sleep 987654' | wc -l)
echo variables: $(grep -c MINE /etc/zshenv)
for place in \"$shares\"/artifact \"$shares\"/build \"$shares\"/cache \"$shares\"/ssh /tmp /root; do
    echo mine > \"$place/mine\"
done
mkdir -p \"$shares/build/closed/inner\" && chmod 000 \"$shares/build/closed\"
echo export MINE=1 >> /etc/zshenv
(sleep 987654 &) >/dev/null 2>&1
";
const FOUND_NOTHING: &str = "files: 0\nprocesses: 0\nvariables: 0";

/// Three steps in a row: one that fails, one that somebody cancels in the middle, and one that is well.
#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn each_step_finds_nothing_of_the_ones_before() {
    let machine = Machine::new("three").await;
    let runtime = machine.runtime();
    let id = machine.start(&runtime).await;
    let (code, output) = machine.server.step(&format!("{LOOK_AND_LEAVE}exit 3"), STEP_TIME).await;
    eprintln!("outside test: the first of three steps fails: {code} {output:?}");
    assert_eq!((code, output.trim()), (3, FOUND_NOTHING), "{}", machine.logs(&id));

    let given = Instant::now();
    machine
        .server
        .give(&format!("{LOOK_AND_LEAVE}touch {FOLDER}/started; sleep 600"));
    let started = machine.file_of_step(&id, "build/started");
    eventually("the second step", || started.exists()).await;
    eprintln!("outside test: the second step runs after {:?}", given.elapsed());
    machine.server.cancel();
    let (code, output) = machine.server.result(STEP_TIME).await;
    eprintln!("outside test: the second is cancelled: {code} {output:?}");
    assert_ne!(code, 0);
    assert_eq!(output.trim(), FOUND_NOTHING);

    let (code, output) = machine.server.step(LOOK_AND_LEAVE, STEP_TIME).await;
    eprintln!("outside test: the third is well: {code} {output:?}");
    assert_eq!((code, output.trim()), (0, FOUND_NOTHING), "{}", machine.logs(&id));
    eventually("the end of the third runner", || {
        machine.logs(&id).matches("started Atlassian's runner").count() == 4
    })
    .await;
    assert_eq!(machine.containers(), [""; 0]);
    assert_eq!(machine.mounts().len(), 1, "{:?}", machine.mounts());

    let logs = machine.logs(&id);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Running);
    assert!(!logs.contains("an earlier step is here: yes"), "{logs}");
    assert_eq!(logs.matches("the runner was asked to end").count(), 3, "{logs}");
    let log = machine.exec(&runtime, &id, HOST_GUEST_JOBS).await;
    for result in ["FAILED", "STOPPED", "PASSED"] {
        assert_eq!(log.matches(&format!("status={result}")).count(), 1, "{log}");
    }
    runtime.teardown(&id).await.unwrap();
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
