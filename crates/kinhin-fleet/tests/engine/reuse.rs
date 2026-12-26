//! Instances whose runners take one job after another (`vm.ephemeral: false`), and those whose runners were registered with
//! what the config says no more. Swift watches neither.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::VmPhase;
use tokio::time::sleep;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_reused_instance_waits_for_the_next_job,
    a_reused_instance_goes_with_its_runner,
    a_strict_instance_is_never_reused,
    an_instance_that_may_not_be_reused_any_more_is_replaced,
    a_runner_without_a_new_label_is_replaced_once_idle,
);

const REUSED: &str = "isolation: shared\nmax_runners: 1\nvm: {ephemeral: false}";
const PLACED: &str = "isolation: shared\nmax_runners: 1\nplacement: {enabled: true}";

/// Lets idle runners count as done four times over.
async fn wait_long(mode: Mode) {
    sleep(match mode {
        Mode::Paused => Duration::from_mins(2),
        Mode::Threads => Duration::from_millis(400),
    })
    .await;
}

async fn started(setup: Setup) -> (World, String) {
    let world = setup.with_idle_runners_done().start().await;
    world.forge().queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    (world, name)
}

async fn a_reused_instance_waits_for_the_next_job(mode: Mode) {
    let (world, name) = started(Setup::new(mode).config(REUSED)).await;
    assert!(!world.docker().routes()[0].ephemeral);
    assert_eq!(world.engine.status().records[0].reused, Some(true));
    for _ in 0..2 {
        // One job more than it takes always waits, so the fleet needs the instance at every moment.
        world.forge().queue(2);
        world.forge().take_job(&name);
        world.until_one(VmPhase::Busy).await;
        world.forge().finish_job(&name, false);
        world.until_one(VmPhase::Ready).await;
        wait_long(mode).await;
        assert_eq!(world.names(), [name.as_str()]);
    }
    // Without a job it is given back like any other.
    world.forge().queue(0);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

async fn a_reused_instance_goes_with_its_runner(mode: Mode) {
    let world = Setup::new(mode).config(REUSED).build();
    world.forge().deregisters.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.engine.pause();
    // As the forges do, for a runner that came and went between two looks.
    world.forge().fake().report_finished(name.as_str());
    world.forge().remove_runner(&name);
    world.until_so("nothing", |status| status.records.is_empty()).await;
    world.stop_clean().await;
}

async fn a_strict_instance_is_never_reused(mode: Mode) {
    let strict = "isolation: strict\nmax_runners: 1\nvm: {ephemeral: false}";
    let (world, name) = started(Setup::new(mode).config(strict)).await;
    assert!(world.docker().routes()[0].ephemeral);
    assert_eq!(world.engine.status().records[0].reused, Some(false));
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.engine.pause();
    world.forge().finish_job(&name, false);
    world.until_so("nothing", |status| status.records.is_empty()).await;
    assert!(world.logged("deleting instance (jobs finished)"));
    world.stop_clean().await;
}

/// Leaves an idle instance of an earlier engine, and starts one with `config`.
async fn found(mode: Mode, config: &'static str, reused: bool, labels: &[&str]) -> World {
    let world = Setup::new(mode).config(config).build();
    world.leave(VmPhase::Ready, |record| {
        record.reused = Some(reused);
        record.runner_sudo = Some(false);
        record.registered_labels = Some(labels.iter().map(|label| (*label).to_owned()).collect());
    });
    world.forge().queue(1);
    world.forge().set_runner(OLD, true, false);
    world.engine.start().await.unwrap();
    world
}

async fn an_instance_that_may_not_be_reused_any_more_is_replaced(mode: Mode) {
    let labels = &["self-hosted", "x64", "arm64", "kinhin-docker"];
    let world = found(mode, "isolation: shared\nmax_runners: 1", true, labels).await;
    world
        .until_so("another instance", |status| {
            status
                .records
                .iter()
                .any(|record| record.id != OLD && record.phase == VmPhase::Ready)
        })
        .await;
    let why = "its runners take more than one job, and vm.ephemeral does not allow that any more";
    assert!(world.logged(why));
    world.stop_clean().await;
}

async fn a_runner_without_a_new_label_is_replaced_once_idle(mode: Mode) {
    let labels = &["self-hosted", "x64", "arm64", "kinhin-docker"];
    let world = found(mode, PLACED, false, labels).await;
    // The old one can still be on its way out when the new one is ready.
    let is_new = |status: &kinhin_fleet::FleetStatus| matches!(status.records.as_slice(), [record] if record.id != OLD && record.phase == VmPhase::Ready);
    world.until_so("only another instance", is_new).await;
    assert!(world.logged("its runners lack a label that the config gives them now"));
    let record = &world.engine.status().records[0];
    let labels = record.registered_labels.as_ref().unwrap();
    assert!(labels.contains(&"kinhin-linux".to_owned()), "{labels:?}");
    // The new one has them all.
    world.passes(3).await;
    assert_eq!(world.names().len(), 1);
    world.stop_clean().await;

    // One that has all it needs stays.
    let world = found(
        mode,
        "isolation: shared\nmax_runners: 1",
        false,
        &["SELF-HOSTED", "X64", "arm64", "kinhin-docker"],
    )
    .await;
    world.passes(3).await;
    assert_eq!(world.names(), [OLD]);
    world.stop_clean().await;
}
