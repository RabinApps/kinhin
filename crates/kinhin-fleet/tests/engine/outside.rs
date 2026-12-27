//! An account whose runner stays outside its guests, because no guest may hold its credential.
//! `OutsideRunnerFleetTests` and `OutsideRunnerDockerFleetTests`.

use std::sync::atomic::Ordering;

use kinhin_domain::{GuestJobs, InstanceState, IsolationMode, RuntimeId, VmPhase, VmRecord};

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    a_runner_starts_outside_where_that_is_served,
    a_refused_account_keeps_no_other_from_running,
    a_runner_outside_goes_on_after_a_restart,
    a_runner_outside_without_a_record_is_known_as_one,
    a_runner_whose_helper_died_is_replaced,
    a_mac_runs_the_steps_in_vms_and_in_containers,
    a_linux_image_without_its_label_gets_no_steps,
    a_floor_goes_to_a_runtime_that_serves_them,
    a_step_that_is_to_come_keeps_its_disk,
    a_warm_vm_is_not_for_a_runner_outside,
);

/// What the fleet asks for in place of a script, where the runner is on this machine.
const READ: &str = "kinhin-host-guest-jobs";

/// `main` is on Bitbucket, and one runner of it is kept.
fn built(mode: Mode, has_trial: bool) -> World {
    let setup = Setup::new(mode).config("min_runners: 1\nmax_runners: 1");
    setup.bitbucket(has_trial).build()
}

async fn a_runner_starts_outside_where_that_is_served(mode: Mode) {
    let setup = Setup::new(mode).config("min_runners: 1\nmax_runners: 1");
    let world = setup.bitbucket(true).with_idle_runners_done().build();
    world.forge().can.read_guests.store(true, Ordering::SeqCst);
    world.forge().can.log(Some(GuestJobs {
        ran_job: false,
        last_outcome: None,
    }));
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    let record = world.engine.status().records.remove(0);
    assert_eq!((record.outside_runner, record.runners), (Some(true), Some(1)));
    assert_eq!(record.isolation.as_deref(), Some("strict"));
    let route = world.docker().routes().remove(0);
    assert!(route.outside_runner);
    assert_eq!(route.isolation.mode, IsolationMode::Strict);
    // Its log is on this machine, where no script is run for it.
    let is_read = || world.docker().scripts().iter().any(|script| script == READ);
    world.until_so("a look at the log", |_| is_read()).await;
    assert_eq!(world.until_one(VmPhase::Ready).await, name);
    assert_eq!(world.alert("isolation"), None);
    world.stop_clean().await;
}

async fn a_refused_account_keeps_no_other_from_running(mode: Mode) {
    let setup = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config("max_runners: 1");
    let world = setup.bitbucket(false).start().await;
    world.forge().queue(1);
    let alert = world.until_alert("isolation").await;
    assert_eq!(
        alert,
        "isolation: strict refuses accounts.main; jobs that need strict wait there; isolation: \
         shared lets them run (`kinhin doctor` says why)"
    );
    assert!(world.logged("accounts.main: isolation: strict refuses this: strict Bitbucket jobs run only in "));
    world.account("other").queue(1);
    world.until_one(VmPhase::Ready).await;
    let record = world.engine.status().records.remove(0);
    assert_eq!(
        (record.platform.as_deref(), record.outside_runner),
        (Some("other"), None)
    );
    world.stop_clean().await;
}

async fn a_runner_outside_goes_on_after_a_restart(mode: Mode) {
    let world = built(mode, true);
    world.leave(VmPhase::Ready, |record| {
        record.outside_runner = Some(true);
        record.isolation = Some("strict".to_owned());
    });
    world.forge().set_runner(OLD, true, false);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    world.passes(2).await;
    assert_eq!(world.names(), [OLD]);
    assert_eq!(world.docker().scripts(), [""; 0], "it is not registered again");
    world.stop_clean().await;
}

async fn a_runner_outside_without_a_record_is_known_as_one(mode: Mode) {
    let world = built(mode, true);
    world.docker().set_state(&old(), InstanceState::Running);
    world.runtime.has_outside_runners.store(true, Ordering::SeqCst);
    // It has a job, so it is kept.
    world.forge().queue(1);
    world.forge().take_job(OLD);
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    let record = world.engine.status().records.remove(0);
    assert_eq!((record.outside_runner, record.runners), (Some(true), Some(1)));
    assert_eq!(record.isolation.as_deref(), Some("strict"));
    world.stop_clean().await;
}

async fn a_runner_whose_helper_died_is_replaced(mode: Mode) {
    let world = built(mode, true);
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    let id = kinhin_domain::InstanceNaming::default()
        .existing_instance_id(&name)
        .unwrap();
    world.docker().set_state(&id, InstanceState::Stopped);
    let is_other = |status: &kinhin_fleet::FleetStatus| {
        let records = &status.records;
        records.len() == 1 && records[0].id != name && records[0].phase == VmPhase::Ready
    };
    world.until_so("another one", is_other).await;
    world.stop_clean().await;
}

const APPLE: &str = "image: ci, platform: linux/arm64, cpus: 2, memory_gb: 4";

/// A started world on a Mac, whose Bitbucket holds a runner to its scope as the real one does.
async fn on_mac(setup: Setup) -> World {
    let world = setup.bitbucket(false).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world
}

fn is_ready(record: &VmRecord, runtime: RuntimeId) -> bool {
    record.phase == VmPhase::Ready && record.runtime_id() == Some(runtime) && record.outside_runner == Some(true)
}

// OutsideRunnerFleetTests.testABitbucketAccountGetsAnOutsideRunner and testContainersServeOnceTheyMay
async fn a_mac_runs_the_steps_in_vms_and_in_containers(mode: Mode) {
    for (setup, runtime) in [
        (
            Setup::new(mode)
                .tart("image: base")
                .config("max_runners: 1\nruntimes: {default: tart}"),
            RuntimeId::Tart,
        ),
        (
            Setup::new(mode)
                .container(APPLE)
                .config("max_runners: 1\nruntimes: {default: appleContainer}"),
            RuntimeId::AppleContainer,
        ),
    ] {
        // Serving these needs no trial.
        let world = on_mac(setup).await;
        world.forge().queue(1);
        let has_one = |status: &kinhin_fleet::FleetStatus| status.records.iter().any(|one| is_ready(one, runtime));
        world.until_so("a runner outside", has_one).await;
        let record = world.engine.status().records.remove(0);
        assert_eq!((record.isolation.as_deref(), record.runners), (Some("strict"), Some(1)));
        assert_eq!(record.softnet, Some(runtime == RuntimeId::Tart));
        world.forge().queue(0);
        world.stop_clean().await;
    }
}

// testAPlainLinuxImageIsRefused
async fn a_linux_image_without_its_label_gets_no_steps(mode: Mode) {
    let setup = Setup::new(mode).tart("runtimes: {default: tart}\nimage: base\nimages: [{name: own, labels: [own]}]");
    let world = setup.config("max_runners: 1").bitbucket(false).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.tart().linux_images.lock().unwrap().insert("own".to_owned());
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["self-hosted own"]);
    let is_told = |world: &World| {
        let alert = world.alert("isolation").unwrap_or_default();
        alert.starts_with("isolation: strict refuses docker, accounts.main on image own;")
    };
    world.until_so("a word about the image", |_| is_told(&world)).await;
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    // It is another image by now.
    world.tart().linux_images.lock().unwrap().clear();
    world.until_one(VmPhase::Ready).await;
    assert_eq!(world.engine.status().records[0].image.as_deref(), Some("own"));
    world.forge().queue(0);
    world.stop_clean().await;
}

// excludeOutsideRunners: Docker on a Mac serves none of them.
async fn a_floor_goes_to_a_runtime_that_serves_them(mode: Mode) {
    let setup = Setup::new(mode).tart("image: base\nruntimes: {default: docker, routes: []}");
    let world = on_mac(setup.config("min_runners: 1\nmax_runners: 1")).await;
    let has_one =
        |status: &kinhin_fleet::FleetStatus| status.records.iter().any(|record| is_ready(record, RuntimeId::Tart));
    world.until_so("a VM for the floor", has_one).await;
    world.stop_clean().await;
}

// OutsideRunnerFleetTests.testUnclonedDiskIsReserved
async fn a_step_that_is_to_come_keeps_its_disk(mode: Mode) {
    let setup = Setup::new(mode).tart("runtimes: {default: tart}\nimage: base\ndisk_gb: 40\nreserve: {disk_gb: 20}");
    let world = setup.config("max_runners: 2").bitbucket(false).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.disk_gb.store(90, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    // Its VM is not there yet, so 50 GB of the 90 are free.
    world.forge().queue(2);
    let notice = "disk pressure: 50 GB free, a new tart instance needs 40 GB + 20 GB reserve — holding spawns";
    assert_eq!(world.until_alert("disk").await, notice);
    assert_eq!(world.names(), [name]);
    world.disk_gb.store(100, Ordering::SeqCst);
    world.until_so("a second one", |status| status.records.len() == 2).await;
    world.forge().queue(0);
    world.stop_clean().await;
}

// testAFleetOfOutsideRunnersKeepsNoWarmVMs
async fn a_warm_vm_is_not_for_a_runner_outside(mode: Mode) {
    let setup = Setup::new(mode)
        .tart("runtimes: {default: tart}\nimage: base\nwarm_pool: 1")
        .config("max_runners: 2");
    let world = on_mac(setup).await;
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}
