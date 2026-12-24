//! Jobs on the machine itself, beside those in Docker. `HostRuntimeTests` and `HostScopeTests` for what the engine
//! does.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{GuestJobs, InstanceNaming, InstanceState, RuntimeId, VmPhase, VmRecord};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    each_job_runs_where_its_route_says,
    a_refused_route_starts_nothing,
    an_account_with_many_repositories_gets_no_runner,
    an_earlier_instance_is_taken_over,
    a_lost_instance_is_found_and_removed,
    a_held_instance_that_ended_is_noticed,
    the_runtime_reads_what_a_runner_logged,
);

const ROUTED: &str = "isolation: shared\nmax_runners: 3\nruntimes: {routes: [{pattern: acme/api@Deploy, runtime: host, \
                      consent: true, isolation: none}]}";
const REFUSED: &str = "isolation: strict\nmax_runners: 3\nruntimes: {routes: [{pattern: acme/api@Deploy, runtime: \
                       host, consent: true}]}";

fn on(record: &VmRecord) -> RuntimeId {
    record.runtime_id().unwrap()
}

async fn each_job_runs_where_its_route_says(mode: Mode) {
    let world = Setup::new(mode).config(ROUTED).start().await;
    world.host.fake.set_live_output(&["\u{1e}KINHIN-STEP 1 1 7\nhello\n"]);
    world.forge().queue_named(&["Deploy / production", "Build"]);
    world.until_phase(VmPhase::Ready, 2).await;
    let records = world.engine.status().records;
    let host = records.iter().find(|record| on(record) == RuntimeId::Host).unwrap();
    let docker = records.iter().find(|record| on(record) == RuntimeId::Docker).unwrap();
    assert_eq!(world.on_host().await, std::slice::from_ref(&host.id));
    assert_eq!(world.containers().await, std::slice::from_ref(&docker.id));
    assert_eq!(
        (host.isolation.as_deref(), host.cpus, host.sandbox),
        (None, None, Some(false))
    );
    let status = world.engine.status();
    let pools: Vec<_> = status.queued_jobs.iter().map(|job| job.pool).collect();
    assert_eq!(pools, [RuntimeId::Host, RuntimeId::Docker]);
    world
        .until_so("a followed job", |_| world.host.delivered.load(Ordering::SeqCst) > 0)
        .await;
    assert!(world.host.fake.scripts().contains(&"kinhin-host-output".to_owned()));

    // Its end removes only its own instance.
    world.forge().take_job(&host.id);
    world
        .until_so("a busy one", |status| {
            status.records.iter().any(|record| record.phase == VmPhase::Busy)
        })
        .await;
    world.forge().queue_named(&["Build"]);
    world.forge().finish_job(&host.id, true);
    // Its processes ended too. The forge alone would not do: the watch may not have seen the runner before it went.
    let host_id = InstanceNaming::default().existing_instance_id(&host.id).unwrap();
    world.host.fake.set_state(&host_id, InstanceState::Stopped);
    world.until_so("one left", |status| status.records.len() == 1).await;
    assert_eq!(world.on_host().await, [""; 0]);
    assert_eq!(world.names(), std::slice::from_ref(&docker.id));
    world.stop_clean().await;
}

async fn a_refused_route_starts_nothing(mode: Mode) {
    let world = Setup::new(mode).config(REFUSED).start().await;
    let alert = world.until_alert("host-sandbox").await;
    assert!(
        alert.contains("host route acme/api@Deploy asks for isolation"),
        "{alert}"
    );
    world.forge().queue_named(&["Deploy", "Build", "Deploy"]);
    let name = world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(world.names(), std::slice::from_ref(&name));
    assert_eq!(world.containers().await, [name]);
    assert_eq!(world.on_host().await, [""; 0]);
    // They still show.
    assert_eq!(world.engine.status().queue_depth, 3);
    world.stop_clean().await;
}

async fn an_account_with_many_repositories_gets_no_runner(mode: Mode) {
    let world = Setup::new(mode).config(ROUTED).start().await;
    world.forge().covers_many.store(true, Ordering::SeqCst);
    world.forge().queue_named(&["Deploy"]);
    let alert = world.until_alert("spawn-backoff").await;
    assert!(alert.contains("host"), "{alert}");
    assert!(world.logged("covers every repository in 'acme/api': host mode needs an account"));
    assert_eq!(world.forge().runner_names(), [""; 0]);
    world.engine.stop().await;
}

/// Leaves an instance on the machine itself behind.
fn leave(world: &World, phase: VmPhase) {
    world.leave(phase, |record| {
        record.set_runtime_id(Some(RuntimeId::Host));
        record.isolation = None;
    });
    world.docker().set_state(&old(), InstanceState::Gone);
    world.host.fake.set_state(&old(), InstanceState::Running);
}

async fn an_earlier_instance_is_taken_over(mode: Mode) {
    let world = Setup::new(mode).config(ROUTED).build();
    leave(&world, VmPhase::Busy);
    world.forge().set_runner(OLD, true, true);
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    assert_eq!(on(&world.engine.status().records[0]), RuntimeId::Host);
    world.stop_clean().await;

    // Nobody can say whether it is there, so its record stays.
    leave(&world, VmPhase::Busy);
    world.forge().set_runner(OLD, true, true);
    let world = world.restarted();
    world
        .host
        .fake
        .control()
        .fail_next(RuntimeOperation::List, || FakeError::new("down").into());
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    assert!(world.logged("could not list host instances"));
    world.stop_clean().await;
}

/// Without a record, and without a route to the machine itself any more.
async fn a_lost_instance_is_found_and_removed(mode: Mode) {
    let setup = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1")
        .quick(|timings| {
            timings.sweep = Duration::from_millis(5);
            timings.orphan = Duration::from_millis(100);
        });
    let world = setup.start().await;
    world.host.fake.set_state(&old(), InstanceState::Running);
    let alert = world.until_alert("orphans").await;
    assert!(alert.contains(OLD), "{alert}");
    // No answer does not mean that it is gone.
    world
        .host
        .fake
        .control()
        .fail_next(RuntimeOperation::List, || FakeError::new("down").into());
    world
        .until_so("a failed sweep", |_| world.logged("orphan sweep could not list host"))
        .await;
    assert!(world.alert("orphans").is_some());
    world.until_so("no alert", |_| world.alert("orphans").is_none()).await;
    world.until_so("no record", |status| status.records.is_empty()).await;
    world.stop_clean().await;
}

async fn a_held_instance_that_ended_is_noticed(mode: Mode) {
    let setup = Setup::new(mode).config(ROUTED).quick(|timings| {
        timings.sweep = Duration::from_millis(5);
        timings.unwatched = Duration::from_millis(10);
    });
    let world = setup.build();
    leave(&world, VmPhase::Registering);
    // Its forge does not say how it goes on.
    world.forge().hide_activity(true);
    world.engine.start().await.unwrap();
    world.until_alert("adoption").await;
    world.host.fake.set_state(&old(), InstanceState::Stopped);
    world.until_so("no instance", |status| status.records.is_empty()).await;
    assert!(world.logged("the held instance no longer runs"));
    world.stop_clean().await;
}

/// In a container a script does it, and there is no shell here to run it.
async fn the_runtime_reads_what_a_runner_logged(mode: Mode) {
    let world = Setup::new(mode).config(ROUTED).with_idle_runners_done().build();
    world.forge().can.read_guests.store(true, Ordering::SeqCst);
    world.forge().can.log(Some(GuestJobs::default()));
    world.forge().queue_named(&["Deploy"]);
    world.engine.start().await.unwrap();
    let gone = "deleting instance (scale down: idle and never used)";
    world.until_so("it goes", |_| world.logged(gone)).await;
    assert!(world.host.fake.scripts().contains(&"kinhin-host-guest-jobs".to_owned()));
    world.engine.stop().await;
    world.assert_nothing_left().await;
}
