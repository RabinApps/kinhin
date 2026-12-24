//! What an earlier kinhin left behind.

use std::env;
use std::fs;
use std::process::{Child, Command};

use kinhin_domain::{InstanceState, Runtime};

use crate::bench::{Bench, Line, all_ended, all_run, id};

pub async fn a_job_outlives_kinhin() {
    for (manner, ends_well) in [("ends", true), ("crashes", false)] {
        let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
        let mut engine = Command::new(env::current_exe().unwrap());
        engine.arg("engine").arg(disk.path()).arg(line.address()).arg(manner);
        // The names the programs give would have these in them if jobs could see them.
        engine
            .env("KINHIN_TOKEN_ACME", "secret")
            .env("CREDENTIALS_DIRECTORY", "/run/credentials");
        assert_eq!(engine.status().unwrap().success(), ends_well);
        let mut programs = line.expect(&["agent", "job"]);
        assert!(all_run(&mut programs));

        let bench = Bench::on(disk.path(), line.address());
        assert_eq!(bench.runtime().existing_instance_ids().await.unwrap(), [id()]);
        assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Running);
        bench.teardown().await;
        assert!(all_ended(programs));
    }
}

/// Another program of the user, which has nothing to do with kinhin.
fn stranger(line: &Line) -> Child {
    let mut stranger = Command::new(env::current_exe().unwrap());
    stranger.args(["job", &line.address(), "stranger"]).spawn().unwrap()
}

pub async fn a_process_with_the_number_of_a_runner_is_left_alone() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    bench.provision().await.unwrap();
    let mut stranger = stranger(&line);
    let mut programs = line.expect(&["stranger"]);
    let runner = bench.folder().join("gitea-1");
    fs::create_dir(&runner).unwrap();
    let process = serde_json::json!({ "pid": stranger.id(), "started": "long ago" });
    let record = serde_json::json!({ "supervisor": process, "runner": process });
    fs::write(runner.join("kinhin-processes.json"), record.to_string()).unwrap();
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Stopped);
    bench.teardown().await;

    // The Swift engine writes only the number.
    fs::create_dir_all(&runner).unwrap();
    fs::write(runner.join("daemon.pid"), format!("{}\n", stranger.id())).unwrap();
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Stopped);
    bench.teardown().await;
    assert!(all_run(&mut programs));
    stranger.kill().unwrap();
    stranger.wait().unwrap();
}

pub async fn a_damaged_record_is_no_runner() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    let runner = bench.folder().join("gitea-1");
    fs::create_dir(&runner).unwrap();
    fs::write(bench.folder().join("a-file"), "").unwrap();
    fs::write(runner.join("kinhin-processes.json"), "{").unwrap();
    // There is nothing that says a runner started.
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Running);
    fs::write(runner.join("daemon.pid"), "nonsense").unwrap();
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Stopped);
    fs::remove_file(runner.join("daemon.pid")).unwrap();
    fs::create_dir(runner.join("daemon.pid")).unwrap();
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Running);
    bench.teardown().await;
}

#[cfg(unix)]
pub async fn an_instance_of_the_swift_engine_ends() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    let runner = bench.folder().join("gitea-1");
    fs::create_dir_all(&runner).unwrap();
    fs::write(runner.join(".runner"), "").unwrap();
    let mut agent = Command::new(bench.install("gitea-runner"));
    agent.args(["-c", "config.yaml", "daemon", &line.address(), "job"]);
    let mut agent = agent.current_dir(&runner).spawn().unwrap();
    fs::write(runner.join("daemon.pid"), format!("{}\n", agent.id())).unwrap();
    let programs = line.expect(&["agent", "job"]);
    assert_eq!(bench.runtime().state(&id()).await.unwrap(), InstanceState::Running);
    bench.teardown().await;
    assert!(all_ended(programs));
    agent.wait().unwrap();
}

/// Their parents ended, so only their session, or on Linux their new parent, tells whose they are.
#[cfg(unix)]
pub async fn orphans_end_with_their_instance() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    bench.start(&["orphans"]).await;
    let mut programs = line.expect(&["agent", "job", "job-of-its-own"]);
    // On macOS nothing links that one to the runner any more.
    let mut on_its_own = programs.pop();
    let own = on_its_own.take_if(|_| cfg!(target_os = "macos"));
    programs.extend(on_its_own);
    bench.teardown().await;
    assert!(all_ended(programs));
    // It ends with this connection.
    drop(own);
}
