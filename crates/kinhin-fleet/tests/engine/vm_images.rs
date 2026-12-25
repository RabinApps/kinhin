//! Jobs in VMs of several images: `NamedImageRoutingTests` and `MinIdleEngineTests`.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{InstanceState, RuntimeId, VmPhase};

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    images_and_container_pools_share_a_queue,
    a_job_that_only_a_container_fits_boots_no_vm,
    a_job_gets_a_vm_of_its_image,
    an_image_keeps_its_idle_runners,
    a_missing_image_holds_only_its_own_jobs,
    a_missing_default_image_leaves_the_others,
    macos_vms_of_all_images_count_together,
    a_vm_of_an_image_is_adopted_as_such,
    a_vm_of_an_image_that_is_gone_is_retired,
    only_macos_vms_are_shared,
    a_pinned_job_that_no_vm_can_run_waits,
    a_pinned_job_gets_its_image_first,
);

const IMAGES: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nimages: [{name: xcode, labels: [xcode]}]";
const FLOOR: &str = "runtimes: {default: tart}\nimage: base\nimages: [{name: xcode, labels: [xcode], min_idle: 1}]";
const LINUX: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nimages: [{name: xcode, labels: [xcode]}, \
                     {name: linux, labels: [linux], base_image: 'ghcr.io/cirruslabs/ubuntu:latest'}]";
/// The config of a Mac with VMs by default and containers besides. The world has no other place for these.
const MIXED: &str = "isolation: shared\nmax_runners: 4\nruntimes: {default: tart, budget: {appleContainer: 0.5}}\n\
                     labels: [self-hosted, macos]\nimage: base";
const SHARED: &str = "isolation: shared\nmax_runners: 4";

/// The image of each instance, in order.
fn images(world: &World) -> Vec<Option<String>> {
    let records = world.engine.status().records;
    let mut images: Vec<_> = records.into_iter().map(|record| record.image).collect();
    images.sort();
    images
}

fn of(names: &[Option<&str>]) -> Vec<Option<String>> {
    names.iter().map(|name| name.map(str::to_owned)).collect()
}

fn lack(world: &World, images: &[&str]) {
    let missing = images.iter().map(|image| (*image).to_owned());
    *world.tart().without_image.lock().unwrap() = Some(missing.collect());
}

async fn stop(world: World) {
    world.forge().queue(0);
    world.stop_clean().await;
}

// testLabeledJobsCloneTheNamedImage, testUnlabeledJobsStayOnTheMainImage
async fn a_job_gets_a_vm_of_its_image(mode: Mode) {
    let world = Setup::new(mode).tart(IMAGES).config(SHARED).start().await;
    world.forge().queue_labeled(&["xcode", "self-hosted"]);
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(3).await;
    assert_eq!(images(&world), of(&[None, Some("xcode")]));
    let mut cloned: Vec<_> = world
        .tart()
        .fake
        .routes()
        .into_iter()
        .map(|route| route.image)
        .collect();
    cloned.sort();
    assert_eq!(cloned, ["base", "xcode"]);
    let mut asked = world.engine.status().queued_jobs;
    asked.sort_by(|one, other| one.name.cmp(&other.name));
    let asked: Vec<_> = asked.iter().map(|job| job.image.as_deref()).collect();
    assert_eq!(asked, [Some("xcode"), Some("base")]);
    stop(world).await;
}

// testAnImagesFloorRegistersAnIdleRunnerWithNothingQueued
async fn an_image_keeps_its_idle_runners(mode: Mode) {
    let world = Setup::new(mode).tart(FLOOR).config(SHARED).start().await;
    let first = world.until_one(VmPhase::Ready).await;
    world.passes(2).await;
    let record = &world.engine.status().records[0];
    assert_eq!(
        (record.image.as_deref(), record.platform.as_deref()),
        (Some("xcode"), Some("main"))
    );
    assert_eq!(world.forge().runner_names(), [first.as_str()]);
    // A busy one is no idle one, so another takes its place.
    world.forge().start_job(&first);
    world.until_so("another", |status| status.records.len() == 2).await;
    assert_eq!(images(&world), of(&[Some("xcode"), Some("xcode")]));
    stop(world).await;
}

// testAnUnpreparedImagesFloorIsSkipped, testAnUnpreparedImagesFloorTakesNoRoomFromAPreparedOne
async fn a_missing_image_holds_only_its_own_jobs(mode: Mode) {
    let world = Setup::new(mode)
        .tart(FLOOR)
        .config("isolation: shared\nmax_runners: 1")
        .build();
    lack(&world, &["xcode"]);
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["xcode", "self-hosted"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(images(&world), of(&[None]));
    let alert = "Tart VMs of xcode are held: this image is not on this Mac. Make it with `kinhin image prepare --image \
                 xcode`, or take it out of `images:`; their jobs wait";
    assert_eq!(world.alert("tart-image:xcode").unwrap(), alert);
    assert_eq!((world.alert("tart-image"), world.alert("spawn-backoff")), (None, None));
    stop(world).await;
}

async fn a_missing_default_image_leaves_the_others(mode: Mode) {
    let world = Setup::new(mode)
        .tart(IMAGES)
        .config("isolation: shared\nmax_runners: 4\nmin_runners: 2")
        .build();
    lack(&world, &["base"]);
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["self-hosted", "xcode"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(images(&world), of(&[Some("xcode")]));
    let alert = world.alert("tart-image").unwrap();
    assert!(
        alert.starts_with("Tart VMs of base are held: this image is not on this Mac"),
        "{alert}"
    );
    stop(world).await;
}

async fn macos_vms_of_all_images_count_together(mode: Mode) {
    let world = Setup::new(mode)
        .tart(LINUX)
        .config("isolation: shared\nmax_runners: 6")
        .start()
        .await;
    let jobs = [
        "xcode",
        "xcode",
        "self-hosted",
        "self-hosted",
        "linux",
        "linux",
        "linux",
    ];
    world.forge().queue_labeled(&jobs);
    world.until_phase(VmPhase::Ready, 5).await;
    world.passes(3).await;
    let found = images(&world);
    let linux = found.iter().filter(|image| image.as_deref() == Some("linux"));
    assert_eq!((found.len(), linux.count()), (5, 3), "{found:?}");
    stop(world).await;
}

fn leave(world: &World, image: &str) {
    world.tart().fake.set_state(&old(), InstanceState::Running);
    world.leave(VmPhase::Ready, |record| {
        record.set_runtime_id(Some(RuntimeId::Tart));
        record.image = Some(image.to_owned());
    });
    world.docker().set_state(&old(), InstanceState::Gone);
    world.forge().set_runner(OLD, true, false);
}

async fn a_vm_of_an_image_is_adopted_as_such(mode: Mode) {
    let world = Setup::new(mode).tart(IMAGES).config(SHARED).build();
    leave(&world, "xcode");
    // It serves the one job, and is no runner for the other.
    world.forge().queue_labeled(&["xcode", "self-hosted"]);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    let names = world.until_phase(VmPhase::Ready, 2).await;
    world.passes(2).await;
    assert!(names.contains(&OLD.to_owned()) && names == world.names());
    assert_eq!(images(&world), of(&[None, Some("xcode")]));
    stop(world).await;
}

async fn a_vm_of_an_image_that_is_gone_is_retired(mode: Mode) {
    let world = Setup::new(mode).tart(IMAGES).config(SHARED).build();
    leave(&world, "older");
    world.forge().queue(1);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world
        .until_so("a new VM", |status| {
            status.records.len() == 1 && status.records[0].id != OLD && status.records[0].phase == VmPhase::Ready
        })
        .await;
    assert!(world.logged("deleting instance (its image is no longer configured)"));
    stop(world).await;
}

// StrictSharedGuestTests, for a fleet with images of both kinds
async fn only_macos_vms_are_shared(mode: Mode) {
    let world = Setup::new(mode)
        .tart(LINUX)
        .config("runners_per_vm: 2\nmax_runners: 6")
        .build();
    *world.tart().linux_images.lock().unwrap() = BTreeSet::from(["linux".to_owned()]);
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["xcode", "xcode", "linux", "linux"]);
    world.until_phase(VmPhase::Ready, 3).await;
    world.passes(3).await;
    let status = world.engine.status();
    let mut found: Vec<_> = status
        .records
        .into_iter()
        .map(|record| (record.image.unwrap(), record.runners))
        .collect();
    found.sort();
    let expected = [("linux", 1), ("linux", 1), ("xcode", 2)];
    assert_eq!(
        found,
        expected.map(|(image, runners)| (image.to_owned(), Some(runners)))
    );
    // Six VMs, two of them with two runners.
    assert_eq!((status.capacity_cap, status.job_capacity), (6, 8));
    stop(world).await;
}

// QueuePinTests, for jobs that no image can run
async fn a_pinned_job_that_no_vm_can_run_waits(mode: Mode) {
    let world = Setup::new(mode).tart(IMAGES).config(SHARED).build();
    world.forge().queue_labeled(&["gpu"]);
    world.engine.start().await.unwrap();
    // Any label may be one that only the forge knows.
    world.until_one(VmPhase::Ready).await;
    let id = world.engine.status().queued_jobs[0].id.clone();
    world.engine.pin_job(&id).unwrap();
    world
        .until_so("a reason", |status| status.queued_jobs[0].unservable.is_some())
        .await;
    let job = &world.engine.status().queued_jobs[0];
    let why = "no configured image or base runner provides gpu";
    assert_eq!((job.unservable.as_deref(), job.image.as_deref()), (Some(why), None));
    // It is no demand any more, so its VM is one too many, and nothing takes its place.
    world.until_phase(VmPhase::Ready, 0).await;
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    stop(world).await;
}

async fn a_pinned_job_gets_its_image_first(mode: Mode) {
    for (pinned, expected) in [("main#2", Some("xcode")), ("main#0", None)] {
        let world = Setup::new(mode)
            .tart(IMAGES)
            .config("isolation: shared\nmax_runners: 1")
            .start()
            .await;
        world.engine.drain(Duration::MAX);
        // More wait for each of the others.
        let all = ["self-hosted", "self-hosted", "xcode"];
        let other = ["self-hosted", "xcode", "xcode"];
        world
            .forge()
            .queue_labeled(if expected.is_some() { &all } else { &other });
        world.until_so("a queue", |status| status.queued_jobs.len() == 3).await;
        world.engine.pin_job(pinned).unwrap();
        // One that began before may still plan without the pin.
        world.passes(1).await;
        world.engine.undrain();
        world.until_one(VmPhase::Ready).await;
        assert_eq!(images(&world), of(&[expected]), "{pinned}");
        stop(world).await;
    }
}

/// Found on a Mac: the forge is asked for the job because the pool has its labels, and VMs started that never got it.
async fn a_job_that_only_a_container_fits_boots_no_vm(mode: Mode) {
    let world = Setup::new(mode)
        .container("image: tools, pools: {node: {labels: [node]}}")
        .tart("see below")
        .config(MIXED)
        .start()
        .await;
    world.forge().queue_labeled(&["node"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(2).await;
    let status = world.engine.status();
    assert_eq!(status.records[0].pool.as_deref(), Some("node"));
    assert_eq!(status.queued_jobs[0].pool, RuntimeId::AppleContainer);
    assert_eq!(status.queued_jobs[0].unservable, None);
    world.forge().queue(0);
    world.stop_clean().await;
}

/// Each job goes to one of its own kind, and the other kind does not count it.
async fn images_and_container_pools_share_a_queue(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme/web"), ("other", "acme/api")])
        .container("image: tools, pools: {node: {labels: [node]}, rust: {labels: [rust]}}")
        // The config of a Mac with containers has no other place for VMs.
        .tart("see below")
        .config(
            "isolation: shared\nmax_runners: 4\nruntimes: {default: tart, budget: {appleContainer: 0.5}}\nimage: base\nimages: [{name: xcode, labels: \
             [xcode]}]",
        )
        .start()
        .await;
    world.account("main").queue_labeled(&["xcode"]);
    world.account("other").queue_labeled(&["kinhin-container-node"]);
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(2).await;
    let status = world.engine.status();
    let mut found: Vec<_> = status
        .records
        .iter()
        .map(|record| {
            (
                record.platform.as_deref(),
                record.image.as_deref(),
                record.pool.as_deref(),
            )
        })
        .collect();
    found.sort();
    assert_eq!(
        found,
        [(Some("main"), Some("xcode"), None), (Some("other"), None, Some("node"))]
    );
    world.account("main").queue(0);
    world.account("other").queue(0);
    world.stop_clean().await;
}
