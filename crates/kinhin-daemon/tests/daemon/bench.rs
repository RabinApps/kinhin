//! Benchmarks, as a client starts, follows and cancels them.

use std::io::ErrorKind;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_daemon::Client;
use kinhin_domain::{InstanceNaming, InstanceState, RuntimeId};
use kinhin_features::bench::default_options;
use kinhin_schema::rpc::{
    BenchmarkOptions, BenchmarkOutcome, BenchmarkRunStatus, BenchmarkRunStatusState as State, FleetStatus,
    MachineJobKind, RpcMethod, VmPhase,
};
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use serde_json::json;

use crate::calls::refusal;
use crate::world::{CONFIG, World, until};

/// Boots an instance of `runtime`.
pub fn boot(runtime: &str) -> BenchmarkOptions {
    BenchmarkOptions {
        suites: vec!["boot".to_owned().into()],
        runtimes: Some(vec![runtime.to_owned().into()]),
        confirmed: true,
        ..default_options()
    }
}

/// Finds the program and the image of a runtime.
pub fn with_images(world: World) -> World {
    world.outside.tools.lock().unwrap().1 = Arc::new(|name| Some(PathBuf::from("/opt").join(name)));
    world
}

/// How the newest run ended.
async fn end_of_run(client: &Client) -> BenchmarkRunStatus {
    let is_over = async || client.bench_status(None).await.unwrap().state != State::Running;
    until("the benchmark ends", is_over).await;
    client.bench_status(None).await.unwrap()
}

fn is_clean(runtime: &FakeRuntime) -> bool {
    let removed = runtime.control().subjects(RuntimeOperation::Teardown);
    let made = runtime.control().subjects(RuntimeOperation::Provision);
    made.iter().all(|id| removed.contains(id))
}

#[tokio::test]
async fn a_benchmark_holds_the_fleet_and_leaves_a_report() {
    let world = with_images(World::new());
    let daemon = world.start().await;
    let client = &daemon.client;
    daemon.until_status("the fleet runs", |status| status.running).await;
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::Provision);
    let id = client.bench_start(&boot("docker")).await.unwrap();
    parked.reached().await;
    let status = daemon.status().await;
    assert_eq!(status.machine_job, Some(MachineJobKind::Benchmark));
    assert!(status.paused, "no job takes what is measured");
    let again = client.bench_start(&boot("docker")).await.unwrap_err();
    let running = format!("a benchmark is already running ({id})");
    assert!(again.to_string().contains(&running), "{again}");
    parked.release();

    let run = end_of_run(client).await;
    assert_eq!((run.state, run.error), (State::Finished, None));
    let report = run.report.unwrap();
    assert_eq!(report.suites[0].status, BenchmarkOutcome::Ran);
    let status = daemon.status().await;
    assert_eq!((status.machine_job, status.paused), (None, false));
    assert!(is_clean(&world.outside.runtime));

    let listed = client.bench_reports().await.unwrap();
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].run_id, id);
    assert_eq!(client.bench_report(id).await.unwrap(), report);
    for unknown in ["bench-1", "../config", ""] {
        let error = client.bench_report(unknown.to_owned()).await.unwrap_err();
        let expected = format!("no benchmark run '{unknown}'");
        assert!(error.to_string().ends_with(&expected), "{error}");
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_cancelled_benchmark_lets_the_fleet_go_on() {
    let world = with_images(World::new());
    let daemon = world.start().await;
    let client = &daemon.client;
    daemon.until_status("the fleet runs", |status| status.running).await;
    assert!(!client.bench_cancel(None).await.unwrap());
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::Provision);
    client.bench_start(&boot("docker")).await.unwrap();
    parked.reached().await;
    assert!(client.bench_cancel(None).await.unwrap());
    parked.release();
    assert_eq!(end_of_run(client).await.state, State::Cancelled);
    assert!(!daemon.status().await.paused);
    assert!(is_clean(&world.outside.runtime));

    // The end of the daemon is the end of its benchmark, whose instance does not stay.
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::Provision);
    client.bench_start(&boot("docker")).await.unwrap();
    parked.reached().await;
    let ending = daemon.ask_to_end();
    parked.release();
    ending.await.unwrap().unwrap();
    assert!(is_clean(&world.outside.runtime));
}

#[tokio::test]
async fn what_makes_no_sense_is_refused_before_it_starts() {
    let world = with_images(World::new());
    let daemon = world.start().await;
    let client = &daemon.client;
    let mut asked = boot("docker");
    asked.iterations = Some(0);
    let error = refusal(client, RpcMethod::BenchStart, &asked).await;
    assert!(error.contains("iterations"), "{error}");
    world.os.fail(Call::Random, 1, ErrorKind::Other);
    let error = client.bench_start(&boot("docker")).await.unwrap_err();
    assert!(error.to_string().contains("the name of the run"), "{error}");
    let asked = json!({"kind": "benchmark"});
    let error = refusal(client, RpcMethod::JobStart, &asked).await;
    assert!(error.contains("benchmark"), "{error}");
    client.command(RpcMethod::Drain, None).await.unwrap();
    let error = refusal(client, RpcMethod::BenchStart, &boot("docker")).await;
    assert_eq!(error, "the daemon is about to restart, so it starts nothing new");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_benchmark_needs_a_config_but_no_fleet() {
    let world = with_images(World::empty());
    let daemon = world.start().await;
    let error = daemon.client.bench_start(&boot("docker")).await.unwrap_err();
    assert!(error.to_string().contains("config"), "{error}");
    world.configure(CONFIG);
    daemon.client.bench_start(&boot("docker")).await.unwrap();
    let run = end_of_run(&daemon.client).await;
    assert_eq!((run.state, run.error), (State::Finished, None));

    // A config that this machine cannot do.
    world.configure(&format!("{CONFIG}max_project_images: 3\n"));
    let error = daemon.client.bench_start(&boot("docker")).await.unwrap_err();
    assert!(
        error.to_string().contains("asks for more: max_project_images"),
        "{error}"
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_other_runtimes_are_those_of_this_machine() {
    let world = with_images(World::new());
    *world.outside.vms.lock().unwrap() = Some(Arc::new(FakeRuntime::new(RuntimeId::Tart)));
    let daemon = world.start().await;
    let client = &daemon.client;
    client.bench_start(&boot("tart")).await.unwrap();
    let report = end_of_run(client).await.report.unwrap();
    assert_eq!(report.suites[0].runtime, "tart");
    client.bench_start(&boot("appleContainer")).await.unwrap();
    let run = end_of_run(client).await;
    assert_eq!(run.state, State::Failed);
    let why = "the appleContainer runtime is not ready: Apple containers only run on a Mac";
    assert_eq!(run.error.as_deref(), Some(why));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_fleet_with_instances_is_only_paused_when_that_was_agreed() {
    let world = with_images(World::new());
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let has_one = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Ready);
    daemon.until_status("an instance", has_one).await;
    let asked = BenchmarkOptions {
        confirmed: false,
        ..boot("docker")
    };
    daemon.client.bench_start(&asked).await.unwrap();
    let run = end_of_run(&daemon.client).await;
    assert_eq!(run.state, State::Failed);
    let error = run.error.unwrap();
    assert!(error.contains("1 live"), "{error}");
    assert!(!daemon.status().await.paused);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_daemon_removes_what_a_killed_one_measured() {
    let world = with_images(World::new());
    std::fs::create_dir_all(world.file("bench/bench-20261225-180000-beef")).unwrap();
    let left = InstanceNaming::default().instance_id("kinhin-bench-beef-1").unwrap();
    world.outside.runtime.set_state(&left, InstanceState::Running);
    let daemon = world.start().await;
    let is_gone = async || !world.file("bench/bench-20261225-180000-beef").exists();
    until("the leftovers are gone", is_gone).await;
    let removed = world.outside.runtime.control().subjects(RuntimeOperation::Teardown);
    assert_eq!(removed, ["kinhin-bench-beef-1"]);
    daemon.end().await.unwrap();
}
