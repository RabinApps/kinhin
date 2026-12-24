//! From the folder to the last process.

use std::fs;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, InstanceState, Runtime, RuntimeId};
use tokio_util::sync::CancellationToken;

use crate::bench::{Bench, Line, PATIENCE, all_ended, all_run, ends, id};

pub async fn a_job_runs_until_its_instance_is_removed() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    let runtime = bench.runtime();
    assert_eq!(runtime.id(), RuntimeId::Host);
    assert_eq!(runtime.existing_instance_ids().await.unwrap(), []);
    assert_eq!(runtime.state(&id()).await.unwrap(), InstanceState::Gone);

    // Nothing runs in it yet, which is not an end.
    bench.provision().await.unwrap();
    assert_eq!(runtime.state(&id()).await.unwrap(), InstanceState::Running);
    let address = runtime.await_ready(&id(), PATIENCE, &CancellationToken::new()).await;
    assert_eq!(address.unwrap(), None);

    let started = bench.register(bench.runners(&["job", "job"])).await.unwrap();
    assert_eq!(
        (started.exit_code, started.stdout.as_str()),
        (0, "2 runner(s) started on the host\n")
    );
    let mut programs = line.expect(&["agent", "agent", "job", "job"]);
    assert!(all_run(&mut programs));
    let first = bench.folder().join("gitea-1");
    assert!(!first.join(".kinhin-token").exists());
    assert_eq!(
        fs::read_to_string(first.join("daemon.log")).unwrap(),
        "ready for jobs\n"
    );
    let other = InstanceNaming::default().instance_id("kinhin-2").unwrap();
    fs::create_dir(bench.folder().with_file_name("not-ours")).unwrap();
    assert_eq!(runtime.existing_instance_ids().await.unwrap(), [id()]);
    let states = runtime.states(&[id(), other.clone()]).await.unwrap();
    assert_eq!(
        states.into_iter().collect::<Vec<_>>(),
        [(id(), InstanceState::Running), (other, InstanceState::Gone)]
    );

    bench.teardown().await;
    assert!(all_ended(programs));
    assert_eq!(runtime.state(&id()).await.unwrap(), InstanceState::Gone);
    // Once more does no harm.
    bench.teardown().await;
}

pub async fn a_runner_that_ended_takes_its_jobs_with_it() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    bench.start(&["job"]).await;
    let mut programs = line.expect(&["agent", "job"]);
    let mut job = programs.pop().unwrap();
    // The agent ends with its connection. Not before the job has one too: it could be ended before it is there.
    drop(programs);
    assert!(ends(&mut job, PATIENCE));
    // The one that looked after them ends a moment later.
    while bench.runtime().state(&id()).await.unwrap() == InstanceState::Running {
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Stopped);
    bench.teardown().await;
}

pub async fn a_runner_that_does_not_end_when_asked_is_killed() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let mut bench = Bench::on(disk.path(), line.address());
    bench.settings.grace = Duration::from_millis(200);
    bench.start(&["stubborn"]).await;
    let agent = line.expect(&["agent"]);
    bench.teardown().await;
    assert!(all_ended(agent));
}

/// Also when what looks after the runner hangs.
#[cfg(unix)]
pub async fn an_instance_ends_without_the_help_of_its_supervisor() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    bench.start(&["job"]).await;
    let programs = line.expect(&["agent", "job"]);
    let record = fs::read_to_string(bench.folder().join("gitea-1/kinhin-processes.json")).unwrap();
    let record: serde_json::Value = serde_json::from_str(&record).unwrap();
    let pid = record["supervisor"]["pid"].as_i64().unwrap().try_into().unwrap();
    let pid = rustix::process::Pid::from_raw(pid).unwrap();
    rustix::process::kill_process(pid, rustix::process::Signal::STOP).unwrap();
    bench.teardown().await;
    assert!(all_ended(programs));
}

pub async fn read_only_folders_are_removed_too() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    let cache = bench.folder().join("gitea-1/work/go/mod");
    fs::create_dir_all(&cache).unwrap();
    fs::write(cache.join("go.mod"), "").unwrap();
    for folder in [cache.as_path(), cache.parent().unwrap()] {
        let mut permissions = fs::metadata(folder).unwrap().permissions();
        permissions.set_readonly(true);
        fs::set_permissions(folder, permissions).unwrap();
    }
    bench.teardown().await;
}
