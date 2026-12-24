//! What nobody looks after is found and removed. `WatchdogTests`, `UnwatchedRecordSweepTests`.

use std::time::Duration;

use kinhin_domain::{InstanceNaming, InstanceState, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    an_instance_without_a_record_is_told_and_then_removed,
    an_offline_runner_without_an_instance_is_removed,
    a_held_instance_that_is_gone_is_noticed,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

fn setup(mode: Mode) -> Setup {
    Setup::new(mode).config(SHARED).quick(|timings| {
        timings.sweep = Duration::from_millis(5);
        timings.orphan = Duration::from_millis(100);
        timings.unwatched = Duration::from_millis(10);
    })
}

fn failure() -> FakeError {
    FakeError::new("down")
}

/// `WatchdogTests.testUnmanagedInstanceIsReportedThenRemovedAfterTheGrace`
async fn an_instance_without_a_record_is_told_and_then_removed(mode: Mode) {
    let world = setup(mode).start().await;
    let mine = InstanceNaming::default().existing_instance_id("kinhin-mine").unwrap();
    world.docker().set_state(&mine, InstanceState::Running);
    world.docker().set_state(&old(), InstanceState::Running);
    let alert = world.until_alert("orphans").await;
    let expected = format!("unmanaged instance(s) with no record: {OLD} (removed if they stay unclaimed)");
    assert_eq!(alert, expected);
    let control = world.docker().control();
    // A listing that fails proves nothing, and forgets nothing.
    control.fail_next(RuntimeOperation::List, || failure().into());
    world
        .until_so("a warning", |_| {
            world.logged("orphan sweep could not list docker: down")
        })
        .await;
    control.fail_next(RuntimeOperation::Teardown, || failure().into());
    world.until_so("it is gone", |_| world.logged("instance deleted")).await;
    assert_eq!(control.subjects(RuntimeOperation::Teardown), [OLD, OLD]);
    world.until_so("no alert", |_| world.alert("orphans").is_none()).await;
    assert_eq!(world.containers().await, ["kinhin-mine"]);
    world.engine.stop().await;
}

async fn an_offline_runner_without_an_instance_is_removed(mode: Mode) {
    let world = setup(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .start()
        .await;
    let forge = world.account("main");
    let online = "kinhin-1796990000-0000000f";
    forge.set_runner(&format!("{OLD}-r2"), false, false);
    forge.set_runner(online, true, false);
    forge.set_runner("somebody", false, false);
    // A forge that does not answer costs the others nothing.
    let down = || failure().into();
    world
        .account("other")
        .control()
        .fail_always(ForgeOperation::Runners, down);
    forge
        .control()
        .fail_next(ForgeOperation::DeleteRunner, || failure().into());
    let warning = format!("could not remove orphaned runner {OLD}-r2: down");
    world.until_so("a failure", |_| world.logged(&warning)).await;
    world.until_so("it is gone", |_| forge.runner_names().len() == 2).await;
    assert_eq!(forge.runner_names(), [online, "somebody"]);
    world.engine.stop().await;
}

/// `UnwatchedRecordSweepTests`
async fn a_held_instance_that_is_gone_is_noticed(mode: Mode) {
    let world: World = setup(mode).build();
    world.leave(VmPhase::Booting, |_| {});
    let world = world.restarted();
    world
        .forge()
        .control()
        .fail_always(ForgeOperation::Runners, || failure().into());
    world.engine.start().await.unwrap();
    world.until_alert("adoption").await;
    let control = world.docker().control();
    // It is there, or nobody can tell.
    let listed = control.count(RuntimeOperation::List);
    world
        .until_so("a sweep", |_| control.count(RuntimeOperation::List) > listed + 4)
        .await;
    assert_eq!(world.names(), [OLD]);
    control.fail_after(RuntimeOperation::List, 1, || failure().into());
    world
        .until_so("a warning", |_| {
            world.logged("could not check the held instances: down")
        })
        .await;
    assert_eq!(world.names(), [OLD]);
    world.docker().set_state(&old(), InstanceState::Stopped);
    control.fail_after(RuntimeOperation::List, usize::MAX, || failure().into());
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (the held instance no longer runs)"));
    world.engine.stop().await;
}
