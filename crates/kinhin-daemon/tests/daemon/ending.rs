//! How a daemon ends.

use std::time::Duration;

use kinhin_schema::rpc::{RpcMethod, VmPhase};
use kinhin_testkit::command::Reply;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::{advance, pause};

use crate::bench::{boot, with_images};
use crate::images::with_docker;
use crate::jobs::{image, start};
use crate::world::{World, until};

/// The contract's "SIGTERM leaves the VMs", and `FleetRunStamp`.
#[tokio::test]
async fn the_instances_stay_for_the_next_daemon() {
    let world = World::new();
    world.wait_for_jobs(1);
    let first = world.start().await;
    let status = first
        .until_status("an instance that runs", |status| {
            // Before that there may be nothing yet that the next daemon could find.
            status.records.iter().any(|record| record.phase == VmPhase::Ready)
        })
        .await;
    first.end().await.unwrap();
    assert_eq!(world.outside.runtime.control().count(RuntimeOperation::Teardown), 0);
    assert!(world.file("fleet-running").exists());

    let second = world.start().await;
    let adopted = second.status().await;
    assert_eq!(adopted.records[0].id, status.records[0].id);
    second.end().await.unwrap();
}

#[tokio::test]
async fn a_daemon_that_is_still_starting_ends() {
    let world = World::new();
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::List);
    let daemon = world.launch();
    parked.reached().await;
    parked.release();
    daemon.end().await.unwrap();
}

/// What the Task Scheduler of Windows cannot do. The client still gets its answer, and the instances stay.
#[tokio::test]
async fn a_client_can_ask_it_to_end() {
    let world = World::new();
    let daemon = world.start().await;
    let answer = daemon.client.command(RpcMethod::Shutdown, None).await.unwrap();
    assert_eq!(answer.payload, None);
    assert!(daemon.logged("a client asked the daemon to end"));
    daemon.ended().await.unwrap();
    assert!(world.file("fleet-running").exists());
}

/// A teardown that hangs must not keep the process: launchd would kill it.
#[tokio::test]
async fn an_engine_that_does_not_let_go_is_left_behind() {
    let world = World::new();
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let status = daemon
        .until_status("an instance", |status| !status.records.is_empty())
        .await;
    let client = daemon.client.clone();
    client.command(RpcMethod::Pause, None).await.unwrap();
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::Teardown);
    let id = status.records[0].id.clone();
    let asked = kinhin_schema::rpc::VmDeleteRequest { id };
    let deleting = tokio::spawn(async move { client.command_with(RpcMethod::DeleteVm, &asked).await });
    parked.reached().await;
    let log = daemon.log.clone();
    // The log is written on a thread of its own, and time never jumps while such a thread runs.
    pause();
    let ending = daemon.ask_to_end();
    while !ending.is_finished() {
        advance(Duration::from_millis(100)).await;
    }
    ending.await.unwrap().unwrap();
    let left = "the engine did not let go of the instances in time";
    assert!(log.recent(20).iter().any(|entry| entry.message.starts_with(left)));
    drop(deleting.await);
    parked.release();
}

/// So must one that does not remove what a benchmark ran in.
#[tokio::test]
async fn a_benchmark_that_does_not_end_is_left_behind() {
    let world = with_images(World::new());
    let daemon = world.start().await;
    let mut parked = world.outside.runtime.control().park_next(RuntimeOperation::Teardown);
    daemon.client.bench_start(&boot("docker")).await.unwrap();
    parked.reached().await;
    let log = daemon.log.clone();
    pause();
    let ending = daemon.ask_to_end();
    while !ending.is_finished() {
        advance(Duration::from_millis(100)).await;
    }
    ending.await.unwrap().unwrap();
    let left = "a benchmark did not end in time";
    assert!(log.recent(20).iter().any(|entry| entry.message.starts_with(left)));
    parked.release();
}

/// So must a Docker that does not remove what an image was being made in.
#[tokio::test]
async fn work_that_does_not_end_is_left_behind() {
    let world = World::new();
    let runner = with_docker(&world);
    runner.on("rm", [Reply::Hangs]);
    let daemon = world.start().await;
    start(&daemon.client, image("docker")).await;
    let is_removing = async || runner.calls().iter().any(|call| call.iter().any(|word| word == "rm"));
    until("it cleans up", is_removing).await;
    let log = daemon.log.clone();
    pause();
    let ending = daemon.ask_to_end();
    while !ending.is_finished() {
        advance(Duration::from_millis(100)).await;
    }
    ending.await.unwrap().unwrap();
    let left = "the work on this machine was cancelled and did not end in time";
    assert!(log.recent(20).iter().any(|entry| entry.message == left));
}
