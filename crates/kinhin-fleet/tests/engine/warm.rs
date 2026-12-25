//! VMs that are booted before there is a job: `WarmPoolEngineTests`, and what keeps such a VM from the wrong job.

use std::collections::BTreeSet;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_core::telemetry::{Counter, Gauge, Options, attribute};
use kinhin_domain::{InstanceState, RuntimeId, VmPhase, VmRecord};
use kinhin_fleet::FleetStatus;
use kinhin_fleet::healing::{Outcome, SignalKind};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;
use kinhin_testkit::telemetry::Recorder;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    an_idle_fleet_boots_a_vm_that_no_forge_knows,
    a_job_claims_the_warm_vm,
    a_vm_on_its_way_holds_its_place,
    a_job_gets_no_warm_vm_of_another_image,
    a_missing_image_keeps_no_warm_vm,
    only_an_account_that_would_build_the_same_claims_it,
    a_warm_vm_makes_way_for_a_job,
    a_vm_of_an_older_image_is_replaced,
    a_warm_vm_does_not_outlive_its_engine,
    a_warm_vm_that_stops_is_replaced,
    a_vm_that_does_not_boot_is_removed,
    a_vm_that_is_deleted_while_it_boots_is_gone,
    a_short_disk_keeps_no_warm_vm,
    no_warm_vm_is_made_for_nobody,
    a_warm_vm_that_is_built_in_another_way_by_now_goes,
    the_metrics_count_the_warm_vms,
);

const WARM: &str = "runtimes: {default: tart}\nimage: base\nwarm_pool: 1";
const XCODE: &str = "runtimes: {default: tart}\nimage: base\nimages: [{name: xcode, labels: [xcode], warm_pool: 1}]";
const SHARED: &str = "isolation: shared\nmax_runners: 4";

fn warm(status: &FleetStatus) -> Vec<&VmRecord> {
    let warm = status.records.iter().filter(|record| record.phase == VmPhase::Warm);
    warm.collect()
}

/// Waits for one warm VM, and returns its name.
async fn until_warm(world: &World) -> String {
    world.until_so("a warm VM", |status| warm(status).len() == 1).await;
    warm(&world.engine.status())[0].id.clone()
}

fn made(world: &World) -> Vec<String> {
    world.tart().fake.control().subjects(RuntimeOperation::Provision)
}

fn phase_of(status: &FleetStatus, name: &str) -> Option<VmPhase> {
    let record = status.records.iter().find(|record| record.id == name);
    record.map(|record| record.phase)
}

/// Every VM that was made is removed, also when the engine stops while one is on its way.
async fn stop(world: World) {
    world.forge().queue(0);
    world.stop_clean().await;
    let gone = world.tart().fake.control().subjects(RuntimeOperation::Teardown);
    let left: Vec<_> = made(&world).into_iter().filter(|made| !gone.contains(made)).collect();
    assert_eq!(left, [""; 0]);
}

// testIdleFleetBootsAWarmInstanceWithoutRegisteringIt
async fn an_idle_fleet_boots_a_vm_that_no_forge_knows(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    let name = until_warm(&world).await;
    world.passes(3).await;
    let status = world.engine.status();
    let record = &status.records[0];
    assert_eq!(
        (record.platform.as_deref(), record.pooled, record.image.as_deref()),
        (None, Some(true), None)
    );
    // As for a strict job.
    assert_eq!(
        (record.isolation.as_deref(), record.softnet, record.runners),
        (Some("strict"), Some(true), Some(1))
    );
    assert_eq!(made(&world), [name]);
    assert_eq!(world.tart().fake.scripts(), [""; 0]);
    assert_eq!(world.forge().runner_names(), [""; 0]);
    stop(world).await;
}

// testAJobClaimsTheWarmInstanceInsteadOfCloning
async fn a_job_claims_the_warm_vm(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    let name = until_warm(&world).await;
    world.forge().queue(1);
    world
        .until_so("a claim", |status| phase_of(status, &name) == Some(VmPhase::Ready))
        .await;
    let status = world.engine.status();
    let record = status.records.iter().find(|record| record.id == name).unwrap();
    assert_eq!((record.platform.as_deref(), record.pooled), (Some("main"), None));
    assert_eq!(world.forge().runner_names(), [name.as_str()]);
    // It was made once, and another one takes its place.
    let next = until_warm(&world).await;
    assert!(world.logged("claimed for main"));
    assert_eq!(made(&world), [name.clone(), next]);
    // It is used once.
    world.forge().take_job(&name);
    world
        .until_so("a busy VM", |status| phase_of(status, &name) == Some(VmPhase::Busy))
        .await;
    world.forge().finish_job(&name, true);
    world
        .until_so("its end", |status| phase_of(status, &name).is_none())
        .await;
    assert_eq!(made(&world).iter().filter(|made| **made == name).count(), 1);
    stop(world).await;
}

// testTwoReconcilePassesDoNotDoubleSpawnAnInFlightPoolInstance
async fn a_vm_on_its_way_holds_its_place(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    let mut boot = world.tart().fake.control().park_next(RuntimeOperation::AwaitReady);
    world.engine.start().await.unwrap();
    boot.reached().await;
    world.passes(3).await;
    assert_eq!(made(&world).len(), 1);
    // It cannot be claimed yet, so a job gets a VM of its own.
    world.forge().queue(1);
    world
        .until_so("a VM for the job", |status| {
            status.records.iter().any(|record| record.phase == VmPhase::Ready)
        })
        .await;
    boot.release();
    until_warm(&world).await;
    assert_eq!(made(&world).len(), 2);
    stop(world).await;
}

// testAnImagesWarmPoolClonesFromThatImage, testAnXcodeJobClaimsTheXcodeWarmInstance,
// testABaseJobLeavesTheXcodeWarmInstanceAlone
async fn a_job_gets_no_warm_vm_of_another_image(mode: Mode) {
    let world = Setup::new(mode).tart(XCODE).config(SHARED).start().await;
    let name = until_warm(&world).await;
    assert_eq!(world.tart().fake.routes()[0].image, "xcode");
    world.forge().queue(1);
    world
        .until_so("a VM of its own", |status| {
            status.records.iter().any(|record| record.phase == VmPhase::Ready)
        })
        .await;
    world.passes(2).await;
    let status = world.engine.status();
    assert_eq!(phase_of(&status, &name), Some(VmPhase::Warm));
    assert_eq!(warm(&status)[0].image.as_deref(), Some("xcode"));
    world.forge().queue_labeled(&["self-hosted", "xcode"]);
    world
        .until_so("a claim", |status| phase_of(status, &name) == Some(VmPhase::Ready))
        .await;
    assert_eq!(world.tart().crowd.load(Ordering::SeqCst), 2);
    stop(world).await;
}

// testAnUnpreparedImagesWarmPoolIsSkipped, testAnUnpreparedImagesFloorDoesNotHoldBackTheWarmPool
async fn a_missing_image_keeps_no_warm_vm(mode: Mode) {
    let both = "runtimes: {default: tart}\nimage: base\nwarm_pool: 1\nimages: [{name: xcode, labels: [xcode], warm_pool: 1, \
                min_idle: 1}]";
    let world = Setup::new(mode).tart(both).config(SHARED).build();
    *world.tart().without_image.lock().unwrap() = Some(BTreeSet::from(["xcode".to_owned()]));
    world.engine.start().await.unwrap();
    until_warm(&world).await;
    world.passes(3).await;
    let status = world.engine.status();
    assert_eq!((status.records.len(), status.records[0].image.as_deref()), (1, None));
    stop(world).await;
}

/// A strict VM reaches the internet only, and a shared one is too weak for strict.
async fn only_an_account_that_would_build_the_same_claims_it(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("lax", "acme/web"), ("main", "acme/api")])
        .tart(WARM)
        .config("isolation: shared\nmax_runners: 4\nprojects: [{pattern: acme/api, isolation: strict}]")
        .build();
    world.account("main").fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    let name = until_warm(&world).await;
    assert_eq!(world.engine.status().records[0].isolation.as_deref(), Some("strict"));
    world.account("lax").queue(1);
    let has_own = |status: &FleetStatus| {
        let mut records = status.records.iter();
        records.any(|record| record.phase == VmPhase::Ready && record.platform.as_deref() == Some("lax"))
    };
    world.until_so("a VM of its own", has_own).await;
    let status = world.engine.status();
    assert_eq!(phase_of(&status, &name), Some(VmPhase::Warm));
    let own = status.records.iter().find(|record| record.id != name).unwrap();
    assert_eq!((own.isolation.as_deref(), own.softnet), (Some("shared"), Some(false)));
    world.account("main").queue(1);
    world
        .until_so("a claim", |status| phase_of(status, &name) == Some(VmPhase::Ready))
        .await;
    assert_eq!(world.account("main").runner_names(), [name]);
    world.account("lax").queue(0);
    world.account("main").queue(0);
    world.stop_clean().await;
}

/// macOS runs two VMs, so the job waits until the warm one is gone.
async fn a_warm_vm_makes_way_for_a_job(mode: Mode) {
    let two = "runtimes: {default: tart}\nimage: base\nimages: [{name: xcode, labels: [xcode], warm_pool: 2}]";
    let world = Setup::new(mode).tart(two).config(SHARED).start().await;
    world.until_phase(VmPhase::Warm, 2).await;
    let first = world.engine.status().records[0].id.clone();
    let teardowns = &world.tart().teardowns;
    teardowns.are_held.store(true, Ordering::SeqCst);
    world.forge().queue(1);
    world
        .until_so("a teardown", |_| teardowns.running.load(Ordering::SeqCst) == 1)
        .await;
    world.passes(3).await;
    assert_eq!(made(&world).len(), 2, "its place is not free yet");
    teardowns.are_held.store(false, Ordering::SeqCst);
    teardowns.release.notify_one();
    world
        .until_so("a VM for the job", |status| {
            status.records.iter().any(|record| record.phase == VmPhase::Ready)
        })
        .await;
    world.passes(3).await;
    let status = world.engine.status();
    // The oldest goes first.
    assert_eq!((status.records.len(), phase_of(&status, &first)), (2, None));
    assert!(world.logged("deleting instance (warm VM evicted)"));
    assert_eq!(world.tart().crowd.load(Ordering::SeqCst), 2);
    stop(world).await;
}

fn set_version(world: &World, version: &str) {
    let mut versions = world.tart().versions.lock().unwrap();
    versions.insert("base".to_owned(), version.to_owned());
}

async fn a_vm_of_an_older_image_is_replaced(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    set_version(&world, "one");
    world.engine.start().await.unwrap();
    let old = until_warm(&world).await;
    // While it is replaced nobody can read it.
    world.tart().versions.lock().unwrap().clear();
    world.passes(3).await;
    assert_eq!(world.names(), [old.as_str()]);
    set_version(&world, "two");
    world
        .until_so("a new one", |status| {
            warm(status).first().is_some_and(|record| record.id != old)
        })
        .await;
    assert!(world.logged("deleting instance (its image has changed)"));
    world.passes(3).await;
    assert_eq!(made(&world).len(), 2);
    stop(world).await;
}

fn leave(world: &World, phase: VmPhase, change: impl FnOnce(&mut VmRecord)) {
    world.tart().fake.set_state(&old(), InstanceState::Running);
    world.leave(phase, |record| {
        record.set_runtime_id(Some(RuntimeId::Tart));
        record.platform = None;
        record.pooled = Some(true);
        change(record);
    });
    world.docker().set_state(&old(), InstanceState::Gone);
}

/// The config may be another one by now, and nobody knows whether the image is.
async fn a_warm_vm_does_not_outlive_its_engine(mode: Mode) {
    for phase in [VmPhase::Cloning, VmPhase::Booting, VmPhase::Warm] {
        let world = Setup::new(mode).tart(WARM).config(SHARED).build();
        leave(&world, phase, |_| {});
        let world = world.restarted();
        world.engine.start().await.unwrap();
        let next = until_warm(&world).await;
        assert_ne!(next, OLD);
        world
            .until_so("its end", |status| phase_of(status, OLD).is_none())
            .await;
        assert!(world.logged("deleting instance (a warm VM of an earlier engine)"));
        assert_eq!(world.tart().fake.scripts(), [""; 0]);
        world.stop_clean().await;
    }
    // One that a job had claimed is that job's.
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    leave(&world, VmPhase::Registering, |record| {
        record.platform = Some("main".to_owned());
        record.pooled = None;
    });
    world.forge().queue(1);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world
        .until_so("it goes on", |status| phase_of(status, OLD) == Some(VmPhase::Ready))
        .await;
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_warm_vm_that_stops_is_replaced(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).start().await;
    let name = until_warm(&world).await;
    let control = world.tart().fake.control();
    let id = kinhin_domain::InstanceNaming::default()
        .existing_instance_id(&name)
        .unwrap();
    // One look that fails is no proof.
    control.fail_next(RuntimeOperation::List, || FakeError::new("no list").into());
    world.tart().fake.set_state(&id, InstanceState::Stopped);
    world
        .until_so("a new one", |status| {
            warm(status).first().is_some_and(|record| record.id != name)
        })
        .await;
    assert!(world.logged("deleting instance (the warm VM no longer runs)"));
    assert!(world.alert("spawn-backoff").is_none());
    stop(world).await;
}

async fn a_vm_that_does_not_boot_is_removed(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    let control = world.tart().fake.control();
    control.fail_next(RuntimeOperation::AwaitReady, || FakeError::new("no address").into());
    world.engine.start().await.unwrap();
    until_warm(&world).await;
    // When it fails while a pass runs, that pass makes the new one, and only the next pass removes it.
    world
        .until_so("it is removed", |_| {
            world.logged("deleting instance (failed: no address)")
        })
        .await;
    assert_eq!(made(&world).len(), 2);
    stop(world).await;
}

async fn a_vm_that_is_deleted_while_it_boots_is_gone(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    let mut boot = world.tart().fake.control().park_next(RuntimeOperation::AwaitReady);
    world.engine.start().await.unwrap();
    boot.reached().await;
    let name = world.names().remove(0);
    // It keeps a client from making another.
    world.engine.drain(Duration::MAX);
    world.engine.delete_vm(&name).await.unwrap();
    world.until_phase(VmPhase::Warm, 0).await;
    drop(boot);
    stop(world).await;
}

async fn a_short_disk_keeps_no_warm_vm(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config(SHARED).build();
    world.disk_gb.store(20, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.passes(3).await;
    assert_eq!((world.names().len(), world.alert("disk")), (0, None));
    // Nor while a job waits for room.
    world.forge().queue(1);
    world.until_alert("disk").await;
    world.passes(2).await;
    assert_eq!(world.names(), [""; 0]);
    world.forge().queue(0);
    world.disk_gb.store(1_000, Ordering::SeqCst);
    until_warm(&world).await;
    stop(world).await;
}

/// A server without a limit of one job gets no strict VM.
async fn no_warm_vm_is_made_for_nobody(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).build();
    world.forge().fake().set_limited_to_one_job(Some(false));
    world.engine.start().await.unwrap();
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    stop(world).await;
}

/// The image turns out to be one of Linux, whose strict VMs get one runner.
async fn a_warm_vm_that_is_built_in_another_way_by_now_goes(mode: Mode) {
    let world = Setup::new(mode).tart(WARM).config("runners_per_vm: 2").build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    let old = until_warm(&world).await;
    assert_eq!(world.engine.status().records[0].runners, Some(2));
    world.tart().linux_images.lock().unwrap().insert("base".to_owned());
    world
        .until_so("a new one", |status| {
            warm(status).first().is_some_and(|record| record.id != old)
        })
        .await;
    assert!(world.logged("deleting instance (a new warm VM would be another)"));
    assert_eq!(warm(&world.engine.status())[0].runners, Some(1));
    stop(world).await;
}

async fn the_metrics_count_the_warm_vms(mode: Mode) {
    let two = "runtimes: {default: tart}\nimage: base\nimages: [{name: xcode, labels: [xcode], warm_pool: 2}]";
    let world = Setup::new(mode).tart(two).config(SHARED).build();
    let recorder: Arc<Recorder> = Recorder::of(world.log.telemetry(), Options::default());
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Warm, 2).await;
    let shown = || recorder.read().shown(Gauge::WarmSize).unwrap_or_default();
    world
        .until_so("the gauge", |_| shown().first().is_some_and(|line| line.value > 1.0))
        .await;
    assert_eq!(shown()[0].attributes[attribute::IMAGE], "xcode");
    world.forge().queue_labeled(&["xcode", "self-hosted"]);
    world.until_phase(VmPhase::Ready, 2).await;
    let read = recorder.read();
    let images = |counter| {
        let counted = read.counted(counter).into_iter();
        counted
            .map(|attributes| attributes[attribute::IMAGE].clone())
            .collect::<Vec<_>>()
    };
    assert_eq!(
        (images(Counter::WarmClaims), images(Counter::WarmEvictions)),
        (vec!["xcode".to_owned()], vec!["xcode".to_owned()])
    );
    stop(world).await;
}

#[tokio::test(start_paused = true)]
async fn a_vm_that_is_deleted_before_its_turn_is_never_made() {
    let two = "runtimes: {default: tart}\nimage: base\nwarm_pool: 2";
    let world = Setup::new(Mode::Paused).tart(two).config(SHARED).start().await;
    world.until_so("two records", |status| status.records.len() == 2).await;
    let made_now = made(&world);
    let waiting = world.names().into_iter().find(|name| !made_now.contains(name)).unwrap();
    world.engine.delete_vm(&waiting).await.unwrap();
    world.until_phase(VmPhase::Warm, 2).await;
    assert!(!made(&world).contains(&waiting));
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn an_old_warm_vm_is_replaced() {
    let world = Setup::new(Mode::Paused)
        .tart("runtimes: {default: tart}\nimage: base\nwarm_pool: 1\nwarm_max_age_minutes: 30")
        .config(SHARED)
        .start()
        .await;
    let old = until_warm(&world).await;
    tokio::time::sleep(Duration::from_mins(20)).await;
    assert_eq!(world.names(), [old.as_str()]);
    tokio::time::sleep(Duration::from_mins(20)).await;
    assert_ne!(until_warm(&world).await, old);
    assert!(world.logged("deleting instance (warm VM evicted)"));
    stop(world).await;
}

/// `testIdleReclaimRemovesWarmInstances`: an idle fleet gives them back, and makes new ones once there is work again.
#[tokio::test(start_paused = true)]
async fn an_idle_fleet_gives_its_warm_vms_back() {
    let mut setup = Setup::new(Mode::Paused).tart(WARM).config(SHARED);
    setup.healing = "enabled: true, idle_grace: 60";
    let world = setup.start().await;
    let name = until_warm(&world).await;
    let event = world.until_event(SignalKind::FleetIdle, Outcome::Succeeded).await;
    assert_eq!(event.detail, format!("reclaimed 1 idle instance: {name}"));
    world.passes(5).await;
    assert_eq!(world.names(), [""; 0]);
    world.forge().queue(1);
    until_warm(&world).await;
    assert_eq!(made(&world).len(), 3);
    stop(world).await;
}
