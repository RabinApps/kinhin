//! How a daemon ends.

use std::time::Duration;

use kinhin_schema::rpc::{RpcMethod, VmPhase};
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::{advance, pause};

use crate::world::World;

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
