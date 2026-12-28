//! Jobs in Apple containers, in one pool or in named ones. `RuntimeRoutingTests`, `ContainerPoolFleetTests` and
//! `ContainerPoolImageTests` for what the engine does.

use std::collections::BTreeSet;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceState, ResourceUsage, Runtime as _, RuntimeId, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup, World, old};

scenarios!(
    a_strict_job_gets_a_container_of_its_own,
    each_job_gets_a_runner_from_its_pool,
    a_pool_without_an_image_is_left_out,
    a_refused_pool_starts_nothing,
    a_container_from_before_is_adopted,
    what_an_instance_left_behind_is_swept,
    a_runtime_that_nothing_needs_may_be_missing,
    a_disk_that_is_full_names_the_runtime,
);

const POOLS: &str = "platform: linux/arm64, pools: {big: {image: ci, cpus: 4, labels: [big]}, small: {image: ci, cpus: \
                     2, labels: [small, tiny], min_idle: 1}}";
/// The same, with the big one switched off.
const HALF: &str = "platform: linux/arm64, pools: {big: {image: ci, labels: [big], enabled: false}, small: {image: ci, \
                    labels: [small]}}";
const SHARED: &str = "isolation: shared\nmax_runners: 4";

async fn apples(world: &World) -> Vec<String> {
    let ids = world.apple().fake.existing_instance_ids().await.unwrap();
    ids.iter().map(ToString::to_string).collect()
}

fn pools(world: &World) -> Vec<String> {
    let records = world.engine.status().records.into_iter();
    let mut pools: Vec<_> = records.filter_map(|record| record.pool).collect();
    pools.sort();
    pools
}

async fn a_strict_job_gets_a_container_of_its_own(mode: Mode) {
    let world = Setup::new(mode).container("image: ci").start().await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(apples(&world).await, std::slice::from_ref(&name));
    assert_eq!(world.containers().await, [""; 0]);
    let status = world.engine.status();
    assert_eq!(status.runtime, RuntimeId::AppleContainer);
    assert_eq!(status.records[0].isolation.as_deref(), Some("strict"));
    assert_eq!(status.queued_jobs[0].pool, RuntimeId::AppleContainer);

    let id = &world.apple().fake.existing_instance_ids().await.unwrap()[0];
    let used = ResourceUsage {
        cpu_percent: Some(50.0),
        memory_used_mb: Some(1),
        memory_limit_mb: Some(2),
        disk_used_gb: None,
    };
    world.apple().fake.set_usage(id, used);
    assert_eq!(world.engine.usage().await.by_instance.len(), 1);
    world.forge().queue(0);
    world.stop_clean().await;
    assert_eq!(apples(&world).await, [""; 0]);
}

async fn each_job_gets_a_runner_from_its_pool(mode: Mode) {
    let world = Setup::new(mode).container(POOLS).config(SHARED).start().await;
    // The floor of the one, and nothing in the other.
    world.until_one(VmPhase::Ready).await;
    assert_eq!(pools(&world), ["small"]);
    world.forge().queue_labeled(&["big", "kinhin-container-big", "x64"]);
    world.until_phase(VmPhase::Ready, 3).await;
    world.passes(3).await;
    // No pool has runners for the last job.
    assert_eq!(pools(&world), ["big", "big", "small"]);
    let control = world.apple().fake.control();
    control.fail_next(RuntimeOperation::Usage, || FakeError::new("no stats").into());
    assert_eq!(world.engine.usage().await.by_instance.len(), 0);
    assert!(world.logged("Apple container stats unavailable: no stats"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_pool_without_an_image_is_left_out(mode: Mode) {
    let world = Setup::new(mode).container(POOLS).config(SHARED).build();
    *world.apple().without_image.lock().unwrap() = Some(BTreeSet::from(["big".to_owned()]));
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["big", "kinhin-container-small"]);
    // One for the job, and the idle one that `min_idle` asks for.
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(3).await;
    assert_eq!(pools(&world), ["small", "small"]);
    let notice = "container pool big is skipped: its image ci is not built. Make it with `kinhin image prepare \
                  --container --pool big`; its jobs wait";
    assert_eq!(world.until_alert("container-image:big").await, notice);
    assert!(world.logged(notice));
    assert_eq!(world.alert("container-image:small"), None);
    world.forge().queue(0);
    world.stop_clean().await;

    // Nor does anything start in a pool that is switched off.
    let world = Setup::new(mode).container(HALF).config(SHARED).start().await;
    world.forge().queue_labeled(&["big", "small"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(pools(&world), ["small"]);
    world.forge().queue(0);
    world.stop_clean().await;

    // Images that cannot be listed are no reason to wait.
    let world = Setup::new(mode).container(POOLS).config(SHARED).build();
    *world.apple().without_image.lock().unwrap() = None;
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["big"]);
    world
        .until_so("a big one", |_| pools(&world).contains(&"big".to_owned()))
        .await;
    assert!(world.logged("container image list failed: no list"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_refused_pool_starts_nothing(mode: Mode) {
    let widened = "platform: linux/arm64, pools: {big: {image: ci, flags: [--cap-add, ALL], min_idle: 1}, small: {image: \
                   ci, labels: [small], min_idle: 1}}";
    let world = Setup::new(mode)
        .container(widened)
        .config("max_runners: 4")
        .start()
        .await;
    let alert = world.until_alert("isolation").await;
    assert!(
        alert.contains("isolation: strict refuses container.pools.big;"),
        "{alert}"
    );
    world.forge().queue_labeled(&["kinhin-container-big", "small"]);
    // One for the job, and the idle one that `min_idle` asks for.
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(3).await;
    assert_eq!(pools(&world), ["small", "small"]);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_container_from_before_is_adopted(mode: Mode) {
    let world = Setup::new(mode).container(POOLS).config(SHARED).build();
    world.apple().fake.set_state(&old(), InstanceState::Running);
    world.leave(VmPhase::Ready, |record| {
        record.set_runtime_id(Some(RuntimeId::AppleContainer));
        record.pool = Some("small".to_owned());
        record.runners = Some(1);
        record.isolation = Some("shared".to_owned());
    });
    world.docker().teardown(&old()).await.unwrap();
    world.forge().set_runner(old().as_str(), true, false);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(name, old().as_str());
    world.passes(2).await;
    assert_eq!(pools(&world), ["small"]);
    world.stop_clean().await;

    // The same record on a machine that has no such containers.
    let world = Setup::new(mode).config(SHARED).build();
    world.leave(VmPhase::Ready, |record| {
        record.set_runtime_id(Some(RuntimeId::AppleContainer));
    });
    world.docker().teardown(&old()).await.unwrap();
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.passes(1).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

async fn what_an_instance_left_behind_is_swept(mode: Mode) {
    let setup = Setup::new(mode).container("image: ci").config(SHARED);
    let world = setup.quick(|timings| timings.sweep = Duration::from_millis(5)).build();
    world.apple().is_untidy.store(true, Ordering::SeqCst);
    world.runtime.is_untidy.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let said = "could not clean up after the instances on appleContainer: a busy network";
    world.until_so("a warning", |_| world.logged(said)).await;
    // Docker comes after it, and has nothing to do in this fleet.
    let is_swept = || world.runtime.leftovers.load(Ordering::SeqCst) > 0;
    world.until_so("a sweep of docker", |_| is_swept()).await;
    assert!(!world.logged("instances on docker"));
    world.stop_clean().await;
}

async fn a_runtime_that_nothing_needs_may_be_missing(mode: Mode) {
    let setup = Setup::new(mode).container("image: ci").config(SHARED);
    let world = setup.quick(|timings| timings.sweep = Duration::from_millis(5)).build();
    let control = world.docker().control();
    for _ in 0..2 {
        control.fail_next(RuntimeOperation::List, || FakeError::new("not installed").into());
    }
    world.engine.start().await.unwrap();
    let listed = || control.subjects(RuntimeOperation::List).len();
    world.until_so("three looks", |_| listed() > 2).await;
    assert!(!world.logged("not installed"));
    world.stop_clean().await;

    // Unless an instance may still be there.
    let world = Setup::new(mode).container("image: ci").config(SHARED).build();
    world.leave(VmPhase::Ready, |_| {});
    let control = world.docker().control();
    control.fail_next(RuntimeOperation::List, || FakeError::new("not running").into());
    let world = world.restarted();
    world.engine.start().await.unwrap();
    assert!(world.logged("could not list docker instances (not running); keeping their records"));
    world.engine.stop().await;
}

async fn a_disk_that_is_full_names_the_runtime(mode: Mode) {
    let world = Setup::new(mode)
        .container("image: ci, disk_gb: 35")
        .config(SHARED)
        .build();
    world.disk_gb.store(40, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let alert = world.until_alert("disk").await;
    assert!(
        alert.starts_with("disk pressure: 40 GB free, a new appleContainer instance needs 35 GB + "),
        "{alert}"
    );
    world.engine.stop().await;
}
