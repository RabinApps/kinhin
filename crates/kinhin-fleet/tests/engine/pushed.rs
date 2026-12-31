//! Jobs that come with the config of their runner, as those of Kinhin Relay. The fleet starts one instance for each, asks it
//! how its runner is and tells the forge. `RelayEngineTests`.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, Redactor as _, ResourceUsage, RunnerProcess, Secret, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::Instant;

use crate::forge::{ASK, TestForge};
use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_job_gets_an_instance_and_its_end_is_told,
    a_runner_that_fails_is_told_with_the_reason,
    an_instance_that_cannot_start_the_runner_gives_the_job_up,
    a_job_that_goes_back_first_gets_no_instance,
    no_instance_waits_for_a_job,
    an_instance_that_does_not_answer_is_asked_again,
    an_instance_that_is_lost_is_told,
    a_job_that_is_deleted_by_hand_is_told,
    a_new_token_brings_a_forge_that_does_not_know_the_job,
    a_new_token_before_the_runner_starts_ends_the_instance,
    a_pause_is_shared,
    a_pause_that_cannot_be_told_holds_here,
    a_later_engine_watches_what_runs_and_removes_what_does_not,
);

const TWO: &str = "max_runners: 2\nisolation: shared";

fn pushing(forge: &TestForge) {
    forge.pushes_runs.store(true, Ordering::SeqCst);
    forge.deregisters.store(true, Ordering::SeqCst);
}

fn built(setup: Setup) -> World {
    let world = setup.build();
    pushing(world.forge());
    // No list has its runners.
    world.runtime.registers.store(false, Ordering::SeqCst);
    world
}

async fn started(setup: Setup) -> World {
    let world = built(setup);
    world.engine.start().await.unwrap();
    world
}

/// An instance whose runner works on the one job.
async fn busy(world: &World) -> String {
    world.forge().push(&["r1"]);
    world.until_one(VmPhase::Busy).await
}

async fn until_told(world: &World, expected: &[&str]) {
    let is_so = || world.forge().told() == expected;
    world.until_so(&format!("{expected:?}"), |_| is_so()).await;
}

fn asked(world: &World) -> usize {
    let scripts = world.docker().scripts();
    scripts.iter().filter(|script| *script == ASK).count()
}

async fn a_job_gets_an_instance_and_its_end_is_told(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let name = busy(&world).await;
    let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
    let used = ResourceUsage {
        cpu_percent: Some(10.0),
        ..ResourceUsage::default()
    };
    world.docker().set_usage(&id, used);
    let scripts = world.docker().scripts();
    let config = "config-of-r1-0123456789";
    assert!(scripts[0].starts_with(&format!("register {name} ")), "{scripts:?}");
    assert!(scripts[0].contains(config), "{scripts:?}");
    assert!(!world.redactor().redact(&format!("it said {config}")).contains(config));
    until_told(&world, &["started r1 2/4096", "used r1"]).await;
    // The job stays in the list while it runs, and wants no second instance.
    world.passes(3).await;
    assert_eq!(world.names(), [name.as_str()]);
    let status = world.engine.status();
    assert_eq!((status.queue_depth, status.records[0].reused), (0, Some(false)));

    world.forge().set_process(Some(RunnerProcess::Exited(Some(0))));
    until_told(&world, &["started r1 2/4096", "used r1", "ended r1"]).await;
    world.until_phase(VmPhase::Busy, 0).await;
    assert!(world.logged("jobs finished"));
    world.stop_clean().await;
}

async fn a_runner_that_fails_is_told_with_the_reason(mode: Mode) {
    for (process, expected) in [
        (
            RunnerProcess::Exited(Some(3)),
            "failed r1: The runner exited with status 3.",
        ),
        (
            RunnerProcess::Exited(None),
            "failed r1: The runner exited with status unknown.",
        ),
        (
            RunnerProcess::Gone,
            "failed r1: The runner stopped without reporting how.",
        ),
    ] {
        let world = started(Setup::new(mode).config(TWO)).await;
        busy(&world).await;
        world.forge().set_process(Some(process));
        until_told(&world, &["started r1 2/4096", expected]).await;
        world.until_phase(VmPhase::Busy, 0).await;
        world.stop_clean().await;
    }
}

async fn an_instance_that_cannot_start_the_runner_gives_the_job_up(mode: Mode) {
    let world = built(Setup::new(mode).config(TWO));
    let step = RuntimeOperation::ExecRegistration;
    world
        .docker()
        .control()
        .fail_next(step, || FakeError::new("it broke").into());
    world.engine.start().await.unwrap();
    world.forge().push(&["r1"]);
    until_told(
        &world,
        &["failed r1: The instance could not start the runner: it broke"],
    )
    .await;
    world.until_so("nothing", |status| status.records.is_empty()).await;
    world.stop_clean().await;
}

/// The job is there when the fleet looks at the queue, and not any more when it starts the instance.
async fn a_job_that_goes_back_first_gets_no_instance(mode: Mode) {
    let world = built(Setup::new(mode).config(TWO));
    world.forge().refuses_claims.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().push(&["r1"]);
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    assert_eq!(world.docker().control().count(RuntimeOperation::Provision), 0);
    // It left its place to the next one.
    world.forge().refuses_claims.store(false, Ordering::SeqCst);
    world.until_one(VmPhase::Busy).await;
    world.stop_clean().await;
}

async fn no_instance_waits_for_a_job(mode: Mode) {
    let config = "max_runners: 4\nmin_runners: 2\nisolation: shared\nruntimes: {default: docker}";
    let setup = Setup::new(mode).config(config).container("image: runner, min_idle: 1");
    let world = started(setup).await;
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    world.forge().push(&["r1", "r2", "r3"]);
    world.until_phase(VmPhase::Busy, 3).await;
    world.stop_clean().await;
}

async fn an_instance_that_does_not_answer_is_asked_again(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    busy(&world).await;
    world.forge().set_process(None);
    let before = asked(&world);
    world.until_so("more questions", |_| asked(&world) > before + 2).await;
    world
        .docker()
        .control()
        .fail_next(RuntimeOperation::ExecRegistration, || FakeError::new("busy").into());
    world
        .until_so("a warning", |_| world.logged("could not check its runner: busy"))
        .await;
    assert_eq!(world.names().len(), 1);
    world.forge().set_process(Some(RunnerProcess::Exited(Some(0))));
    until_told(&world, &["started r1 2/4096", "ended r1"]).await;
    world.stop_clean().await;
}

async fn an_instance_that_is_lost_is_told(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let name = busy(&world).await;
    let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
    world.docker().set_state(&id, kinhin_domain::InstanceState::Stopped);
    world.until_so("nothing", |status| status.records.is_empty()).await;
    let told = world.forge().told();
    assert_eq!(told.len(), 2, "{told:?}");
    assert!(told[1].starts_with("failed r1: "), "{told:?}");
    world.stop_clean().await;
}

async fn a_job_that_is_deleted_by_hand_is_told(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let name = busy(&world).await;
    world.engine.delete_vm(&name).await.unwrap();
    world.until_so("nothing", |status| status.records.is_empty()).await;
    let told = world.forge().told();
    assert!(told[1].starts_with("failed r1: "), "{told:?}");
    world.stop_clean().await;
}

/// Another forge for `main`, once it gets a new token.
fn renew(world: &World) -> std::sync::Arc<TestForge> {
    let renewed = std::sync::Arc::new(TestForge::new("main", "acme/api"));
    pushing(&renewed);
    let forge = std::sync::Arc::clone(&renewed);
    world.connector.renewed.lock().unwrap().insert("main", forge);
    renewed
}

fn token() -> Secret<String> {
    Secret::new("fresh".to_owned())
}

async fn a_new_token_brings_a_forge_that_does_not_know_the_job(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let name = busy(&world).await;
    let renewed = renew(&world);
    world.engine.replace_token("main", token()).await.unwrap();
    let before = asked(&world);
    world.until_so("more questions", |_| asked(&world) > before + 2).await;
    assert_eq!(world.names(), [name.as_str()]);
    renewed.set_process(Some(RunnerProcess::Exited(Some(0))));
    world.until_phase(VmPhase::Busy, 0).await;
    world.stop_clean().await;
}

async fn a_new_token_before_the_runner_starts_ends_the_instance(mode: Mode) {
    let world = built(Setup::new(mode).config(TWO));
    let mut boot = world.docker().control().park_next(RuntimeOperation::AwaitReady);
    world.engine.start().await.unwrap();
    world.forge().push(&["r1"]);
    boot.reached().await;
    renew(&world);
    world.engine.replace_token("main", token()).await.unwrap();
    boot.release();
    world.until_so("nothing", |status| status.records.is_empty()).await;
    assert!(world.logged("no Kinhin Relay job is waiting for it any more"));
    world.stop_clean().await;
}

async fn a_pause_is_shared(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    world.engine.pause();
    until_told(&world, &["paused"]).await;
    world.engine.resume();
    until_told(&world, &["paused", "resumed"]).await;
    world.stop_clean().await;

    // One that ends by itself is told too.
    let config = "max_runners: 2\nisolation: shared\nauto_resume: true";
    let world = started(Setup::new(mode).config(config)).await;
    world.engine.pause();
    let is_told = || world.forge().told().last().is_some_and(|last| last == "resumed");
    world.until_so("resumed", |status| !status.paused && is_told()).await;
    world.stop_clean().await;
}

async fn a_pause_that_cannot_be_told_holds_here(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    world.forge().refuses_pause.store(true, Ordering::SeqCst);
    world.engine.pause();
    let text = "could not tell Gitea about the pause of 'main': no pause";
    world.until_so("a warning", |_| world.logged(text)).await;
    world.forge().push(&["r1"]);
    for _ in 0..5 {
        world.engine.poll_now();
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

async fn a_later_engine_watches_what_runs_and_removes_what_does_not(mode: Mode) {
    for phase in [VmPhase::Booting, VmPhase::Registering, VmPhase::Busy] {
        let world = built(Setup::new(mode).config(TWO));
        world.leave(phase, |_| {});
        let world = world.restarted();
        world.engine.start().await.unwrap();
        if phase == VmPhase::Booting {
            world.until_so("nothing", |status| status.records.is_empty()).await;
            assert!(world.logged("its job went back to Kinhin Relay"));
        } else {
            assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
            world.until_so("a question", |_| asked(&world) > 1).await;
            world.forge().set_process(Some(RunnerProcess::Exited(Some(0))));
            world.until_phase(VmPhase::Busy, 0).await;
        }
        assert_eq!(
            world.docker().scripts().iter().filter(|script| *script != ASK).count(),
            0
        );
        world.stop_clean().await;
    }
}

/// The runner does not end, and the instance says so for ever.
#[tokio::test(start_paused = true)]
async fn a_job_that_never_ends_is_given_up() {
    let world = started(Setup::new(Mode::Paused).config(TWO)).await;
    let began = Instant::now();
    busy(&world).await;
    world.until_so("nothing", |status| status.records.is_empty()).await;
    assert!(began.elapsed() >= Duration::from_hours(1));
    assert!(world.logged("watched for too long"));
    let told = world.forge().told();
    assert!(told.last().unwrap().starts_with("failed r1: "), "{told:?}");
    world.stop_clean().await;
}
