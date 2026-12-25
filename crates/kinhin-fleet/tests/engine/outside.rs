//! An account whose runner stays outside its containers, because no guest may hold its credential.
//! `OutsideRunnerFleetTests` and `OutsideRunnerDockerFleetTests`.

use std::sync::atomic::Ordering;

use kinhin_domain::{GuestJobs, InstanceState, IsolationMode, VmPhase};

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    a_runner_starts_outside_where_that_is_served,
    a_refused_account_keeps_no_other_from_running,
    a_runner_outside_goes_on_after_a_restart,
    a_runner_outside_without_a_record_is_known_as_one,
    a_runner_whose_helper_died_is_replaced,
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
