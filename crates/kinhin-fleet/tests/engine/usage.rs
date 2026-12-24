//! The CPU and memory in use. `UsageSamplerTests`, without its Tart and Apple containers.

use std::collections::BTreeMap;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, ResourceUsage, RuntimeId, VmPhase};
use kinhin_fleet::Usage;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::join;
use tokio::time::sleep;

use crate::scenarios;
use crate::world::{Mode, OLD, PROBE_PANICS, Setup, World, old};

scenarios!(
    callers_share_one_sample,
    docker_is_not_asked_about_nothing,
    what_breaks_down_is_not_measured,
    the_end_of_the_engine_does_not_wait_for_docker,
);

const USED: ResourceUsage = ResourceUsage {
    cpu_percent: Some(12.5),
    memory_used_mb: Some(512),
    memory_limit_mb: Some(4_096),
    disk_used_gb: None,
};

/// An instance that uses [`USED`].
async fn started(mode: Mode) -> (World, String) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1")
        .start()
        .await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
    world.docker().set_usage(&id, USED);
    (world, name)
}

fn asked(world: &World) -> usize {
    world.docker().control().count(RuntimeOperation::Usage)
}

fn cpu(usage: &Usage) -> Option<f64> {
    usage.host.unwrap().cpu_percent
}

/// `testAFreshSnapshotCostsNoSample`, `testAStaleSnapshotIsServedImmediatelyWhileItRefreshes`
#[tokio::test(start_paused = true)]
async fn a_sample_serves_for_a_while() {
    let (world, name) = started(Mode::Paused).await;
    let first = world.engine.usage().await;
    assert_eq!(first.by_instance, BTreeMap::from([(name, USED)]));
    assert_eq!((first.host.unwrap().memory_used_gb, cpu(&first)), (8.0, None));
    sleep(Duration::from_millis(1_900)).await;
    assert_eq!(world.engine.usage().await, first);
    assert_eq!(asked(&world), 1);

    let mut call = world.docker().control().park_next(RuntimeOperation::Usage);
    sleep(Duration::from_millis(200)).await;
    assert_eq!(world.engine.usage().await, first, "the old one, at once");
    call.reached().await;
    assert_eq!(world.engine.usage().await, first);
    assert_eq!(asked(&world), 2, "no two at the same time");
    // Too old by now to be given out.
    sleep(Duration::from_secs(30)).await;
    let (next, ()) = join!(world.engine.usage(), async {
        sleep(Duration::from_secs(1)).await;
        call.release();
    });
    assert_eq!(cpu(&next), Some(50.0));
    assert_eq!(asked(&world), 2);
    world.stop_clean().await;
}

/// `testConcurrentCallersShareOneSample`
async fn callers_share_one_sample(mode: Mode) {
    let (world, name) = started(mode).await;
    let mut call = world.docker().control().park_next(RuntimeOperation::Usage);
    let usage = || world.engine.usage();
    let (first, second, third, ()) = join!(usage(), usage(), usage(), async {
        call.reached().await;
        call.release();
    });
    assert_eq!(asked(&world), 1);
    assert_eq!(world.host_samples.load(Ordering::SeqCst), 1);
    assert_eq!(first.by_instance, BTreeMap::from([(name, USED)]));
    assert!(second == first && third == first);
    world.stop_clean().await;
}

async fn docker_is_not_asked_about_nothing(mode: Mode) {
    let world = Setup::new(mode).build();
    let usage = world.engine.usage().await;
    assert!(usage.host.is_some() && usage.by_instance.is_empty());

    // As in Swift, only containers are measured.
    world.leave(VmPhase::Busy, |record| record.set_runtime_id(Some(RuntimeId::Host)));
    world.docker().set_usage(&old(), USED);
    let world = world.restarted();
    assert!(world.engine.status().records.iter().any(|record| record.id == OLD));
    assert_eq!(world.engine.usage().await.by_instance, BTreeMap::new());
    assert_eq!(asked(&world), 0);
}

async fn what_breaks_down_is_not_measured(mode: Mode) {
    let (world, _) = started(mode).await;
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::Usage);
    assert_eq!(world.engine.usage().await, Usage::default());

    world.host_samples.store(PROBE_PANICS, Ordering::SeqCst);
    let world = world.restarted();
    let usage = world.engine.usage().await;
    assert_eq!((usage.host, usage.by_instance.len()), (None, 1));
    world.engine.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_docker_that_fails_is_logged_once() {
    let (world, _) = started(Mode::Paused).await;
    let control = world.docker().control();
    control.fail_always(RuntimeOperation::Usage, || FakeError::new("down").into());
    for _ in 0..3 {
        let usage = world.engine.usage().await;
        assert!(usage.host.is_some() && usage.by_instance.is_empty());
        sleep(Duration::from_mins(1)).await;
    }
    assert_eq!(asked(&world), 3);
    let entries = world.log.recent(5_000);
    let about = entries
        .iter()
        .filter(|entry| entry.message == "Docker stats unavailable: down");
    assert_eq!(about.count(), 1);
    world.stop_clean().await;
}

async fn the_end_of_the_engine_does_not_wait_for_docker(mode: Mode) {
    let (world, _) = started(mode).await;
    let mut call = world.docker().control().park_next(RuntimeOperation::Usage);
    let (usage, ()) = join!(world.engine.usage(), async {
        call.reached().await;
        world.engine.stop().await;
    });
    assert_eq!(usage.by_instance, BTreeMap::new());
    assert!(!world.logged("Docker stats unavailable"));
}
