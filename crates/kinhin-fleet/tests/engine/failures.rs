//! What fails is cleaned up and tried again. `SpawnBackoffEngineTests`, `FleetEdgeTests`,
//! `BackgroundWorkTests`.

use std::io;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, InstanceState, ShellResult, VmPhase, VmRecord};
use kinhin_fleet::FleetStatus;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, old};

scenarios!(
    a_failure_at_any_step_removes_the_instance_and_the_next_one_works,
    a_panic_costs_one_instance_only,
    a_teardown_that_fails_is_tried_again,
    a_teardown_that_is_tried_again_ends_no_job,
    a_teardown_waits_only_for_what_can_still_run,
    leftover_runners_do_not_keep_an_instance,
    at_most_eight_teardowns_run_at_once,
    a_server_that_ignores_one_job_runners_is_remembered,
    without_randomness_nothing_starts,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

fn failure() -> FakeError {
    FakeError::new("it broke")
}

async fn a_failure_at_any_step_removes_the_instance_and_the_next_one_works(mode: Mode) {
    use RuntimeOperation::{AwaitReady, ExecRegistration, Provision, RegistrationScript};
    for step in [
        Some(Provision),
        Some(AwaitReady),
        None,
        Some(RegistrationScript),
        Some(ExecRegistration),
    ] {
        let world = Setup::new(mode).config(SHARED).start().await;
        if let Some(step) = step {
            world.docker().control().fail_next(step, || failure().into());
        } else {
            let mint = ForgeOperation::MintToken;
            world.forge().control().fail_next(mint, || failure().into());
        }
        world.forge().queue(1);
        let name = world.until_one(VmPhase::Ready).await;
        assert!(world.logged("lifecycle failed: it broke"), "{step:?}");
        assert!(world.logged("deleting instance (failed: it broke)"), "{step:?}");
        assert_eq!(world.forge().runner_names(), [name], "{step:?}");
        assert_eq!(
            world.alert("spawn-backoff"),
            None,
            "{step:?}: once can be a coincidence"
        );
        world.stop_clean().await;
    }
}

/// `SpawnBackoffTests.testFirstFailureDoesNotBlockButTheSecondDoes`
#[tokio::test(start_paused = true)]
async fn a_registration_that_keeps_failing_is_tried_less_and_less() {
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    let refused = ShellResult {
        exit_code: 1,
        stdout: "bad token gt".to_owned(),
        stderr: String::new(),
    };
    world.docker().respond_to("register", refused);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let alert = world.until_alert("spawn-backoff").await;
    assert!(
        alert.starts_with("runner starts failing on docker (2 in a row) — retrying in "),
        "{alert}"
    );
    assert!(alert.contains("runner registration failed on kinhin-"), "{alert}");
    assert!(alert.contains(": exit 1: bad token"), "{alert}");
    let start = tokio::time::Instant::now();
    let tries = || world.docker().control().count(RuntimeOperation::Provision);
    world.until_so("a third try", |_| tries() == 3).await;
    assert!(start.elapsed() >= Duration::from_secs(25), "{:?}", start.elapsed());
    world.until_so("a fourth try", |_| tries() == 4).await;
    assert!(start.elapsed() >= Duration::from_secs(80), "{:?}", start.elapsed());
    world.stop_clean().await;
}

async fn a_panic_costs_one_instance_only(mode: Mode) {
    let world = Setup::new(mode).config("isolation: shared\nmax_runners: 2").build();
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::Provision);
    world.engine.start().await.unwrap();
    world.forge().queue(2);
    world.until_phase(VmPhase::Ready, 2).await;
    assert!(world.logged("panicked"));

    // A forge that breaks down counts as one that does not answer.
    world.forge().panic_on_queue(true);
    let alert = world.until_alert("queue:main").await;
    assert!(alert.contains("panicked"), "{alert}");
    world.forge().panic_on_queue(false);
    world
        .until_so("an answer", |_| world.alert("queue:main").is_none())
        .await;

    // So does a whole pass: the next one comes.
    let names = world.names();
    world.forge().queue(3);
    world.disk_gb.store(u32::MAX, Ordering::SeqCst);
    // Its place is planned anew, for which the disk is measured.
    let dead = InstanceNaming::default().existing_instance_id(&names[0]).unwrap();
    world.docker().set_state(&dead, InstanceState::Gone);
    let alert = world.until_alert("reconcile").await;
    assert!(alert.starts_with("reconcile failed: "), "{alert}");
    world.disk_gb.store(1_000, Ordering::SeqCst);
    world.until_so("a pass", |_| world.alert("reconcile").is_none()).await;
    world.until_phase(VmPhase::Ready, 2).await;
    world.stop_clean().await;
}

/// `FleetEdgeTests.testFailedTeardownKeepsTheRecordAndRetries`
async fn a_teardown_that_fails_is_tried_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let control = world.docker().control();
    control.fail_always(RuntimeOperation::Teardown, || failure().into());
    world.forge().queue(0);
    world.until_one(VmPhase::Deleting).await;
    world
        .until_so("a reason", |status| {
            status.records.iter().any(|record| record.error.is_some())
        })
        .await;
    let record = world.engine.status().records.remove(0);
    assert_eq!(record.error.unwrap().as_str(), "teardown failed: it broke");
    world
        .until_so("a retry", |_| control.count(RuntimeOperation::Teardown) >= 2)
        .await;
    assert_eq!(world.names(), [name.as_str()]);
    assert_eq!(world.containers().await, [name.as_str()]);

    // So is one that panics.
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::Teardown);
    world
        .until_so("a panic", |_| world.logged("teardown failed; will retry: task "))
        .await;

    // A stop that cannot remove it keeps the record for the next start.
    world.engine.stop().await;
    assert_eq!(world.stored()[0].phase, VmPhase::Deleting);
    control.fail_after(RuntimeOperation::Teardown, usize::MAX, || failure().into());
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (retrying failed teardown)"));
    world.stop_clean().await;
}

/// Forgejo before 15 lists no runners, so nobody can remove the one of an instance that Docker did not delete, and it
/// takes the next job.
async fn a_teardown_that_is_tried_again_ends_no_job(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.forge().hide_runners();
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let control = world.docker().control();
    control.fail_always(RuntimeOperation::Teardown, || failure().into());
    control.fail_always(RuntimeOperation::List, || failure().into());
    world.forge().queue(0);
    world.until_one(VmPhase::Deleting).await;
    world.until_so("a failure", |_| world.logged("teardown failed;")).await;

    // The runner is back before Docker answers again. Docker stays away until the engine has seen the job: a teardown that
    // was tried just before would otherwise still end it.
    world.forge().start_job(&name);
    let is_seen = |_: &FleetStatus| world.logged("not deleted yet: a job may have started in it");
    world.until_so("its job", is_seen).await;
    control.fail_after(RuntimeOperation::Teardown, usize::MAX, || failure().into());
    control.fail_after(RuntimeOperation::List, usize::MAX, || failure().into());
    world.passes(3).await;
    assert_eq!(world.containers().await, [name.as_str()], "its job runs");

    // Nor does a server that does not say what runs mean that nothing does.
    world.forge().hide_activity(true);
    world.forge().finish_job(&name, true);
    world.passes(3).await;
    assert_eq!(world.containers().await, [name.as_str()]);
    world.forge().hide_activity(false);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

async fn a_teardown_waits_only_for_what_can_still_run(mode: Mode) {
    let left = |change: fn(&mut VmRecord)| {
        let world = Setup::new(mode)
            .accounts(&[("main", "acme/api"), ("other", "acme/web")])
            .config(SHARED)
            .build();
        world.leave(VmPhase::Deleting, change);
        let world = world.restarted();
        for forge in world.runtime.forges.values() {
            forge.hide_runners();
            forge.start_job("some-runner");
        }
        world
    };
    // A stopped instance runs nothing, and one of an account that is no longer there gets no job.
    let stopped = left(|_| {});
    stopped.docker().set_state(&old(), InstanceState::Stopped);
    let foreign = left(|record| record.platform = Some("gone".to_owned()));
    for world in [stopped, foreign] {
        world.engine.start().await.unwrap();
        world.until_phase(VmPhase::Ready, 0).await;
        world.engine.stop().await;
    }

    // Nobody can ask the forge of an account that is not attached. A person who wants it gone need not wait.
    let world = left(|record| record.platform = Some("other".to_owned()));
    world.connector.failures.lock().unwrap().insert("other", usize::MAX);
    world.engine.start().await.unwrap();
    world.passes(3).await;
    assert_eq!(world.containers().await, [OLD]);
    world.engine.delete_vm(OLD).await.unwrap();
    assert_eq!(world.containers().await, [""; 0]);
    world.engine.stop().await;
}

/// The server counts the jobs of the whole scope, and one that is always busy must not keep an instance for ever.
#[tokio::test(start_paused = true)]
async fn a_teardown_waits_no_longer_than_a_job_may_take() {
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    world.leave(VmPhase::Deleting, |_| {});
    let world = world.restarted();
    world.forge().hide_runners();
    world.forge().start_job("some-runner");
    world.engine.start().await.unwrap();
    let start = tokio::time::Instant::now();
    world.until_phase(VmPhase::Ready, 0).await;
    let hours = start.elapsed().as_secs() / 3_600;
    assert_eq!(hours, 6, "{:?}", start.elapsed());
    world.engine.stop().await;
}

async fn leftover_runners_do_not_keep_an_instance(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world
        .forge()
        .control()
        .fail_always(ForgeOperation::DeleteRunner, || failure().into());
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
    assert!(world.logged(&format!("deleting runner {name} failed: it broke")));

    // Nor does a forge that does not answer.
    let world = Setup::new(mode).config(SHARED).start().await;
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    world
        .forge()
        .control()
        .fail_always(ForgeOperation::Runners, || failure().into());
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
    assert!(world.logged("cleaning up stale runner registrations failed: it broke"));
}

/// `BackgroundWorkTests.testStopDeletesConcurrentlyAndWithinItsBudget`
async fn at_most_eight_teardowns_run_at_once(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 10")
        .start()
        .await;
    world.forge().queue(10);
    world.until_phase(VmPhase::Ready, 10).await;
    let teardowns = &world.runtime.teardowns;
    teardowns.are_held.store(true, Ordering::SeqCst);
    let engine = std::sync::Arc::clone(&world.engine);
    let stop = tokio::spawn(async move { engine.stop().await });
    world
        .until_so("eight", |_| teardowns.running.load(Ordering::SeqCst) == 8)
        .await;
    teardowns.are_held.store(false, Ordering::SeqCst);
    for _ in 0..8 {
        teardowns.release.notify_one();
        world
            .until_so("fewer", |_| teardowns.running.load(Ordering::SeqCst) < 8)
            .await;
    }
    teardowns.release.notify_waiters();
    stop.await.unwrap();
    assert_eq!(teardowns.most.load(Ordering::SeqCst), 8);
    world.assert_nothing_left().await;
}

/// `OneJobRunnerTests.testUnenforcedRegistrationIsRecordedForTheDoctorUntilAnEnforcedOne`
async fn a_server_that_ignores_one_job_runners_is_remembered(mode: Mode) {
    let world = Setup::new(mode).config("max_runners: 1").start().await;
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    let mark = world.folder.path().join("one-job-unenforced/main");
    assert!(!mark.exists());
    world.stop_clean().await;

    let world = Setup::new(mode).config("max_runners: 1").build();
    let mark = world.folder.path().join("one-job-unenforced/main");
    let refusal =
        "kinhin: isolation: strict starts no runner here: this server did not register the runner as ephemeral";
    let refused = ShellResult {
        exit_code: 1,
        stdout: String::new(),
        stderr: format!("/bin/bash: line 85: 55 Killed nohup gitea-runner\n{refusal}\n"),
    };
    world.docker().respond_to("register", refused);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let warning = format!("account 'main': {refusal}");
    world
        .until_so("a warning", |_| world.logged(&warning) && mark.exists())
        .await;
    // Without what Bash said before it.
    let failure = format!("exit 1: {refusal}");
    world
        .until_so("a failure", |status| {
            let errors = status.records.iter().filter_map(|record| record.error.as_ref());
            errors.into_iter().any(|error| error.to_string().ends_with(&failure))
        })
        .await;
    // The forge knows it now, and every pass writes it down again.
    std::fs::remove_file(&mark).unwrap();
    world.until_so("a mark", |_| mark.exists()).await;
    world.engine.stop().await;

    let world = Setup::new(mode).config("max_runners: 1").build();
    std::fs::write(world.folder.path().join("one-job-unenforced"), "not a folder").unwrap();
    world.docker().respond_to(
        "register",
        ShellResult {
            exit_code: 1,
            stdout: String::new(),
            stderr: refusal.to_owned(),
        },
    );
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world
        .until_so("a warning", |_| {
            world.logged("could not record what the server of account 'main' can do: ")
        })
        .await;
    world.engine.stop().await;
}

async fn without_randomness_nothing_starts(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    // The name of the temporary file of the store needs some too, but nothing is written before the first instance.
    world.os.fail(Call::Random, 1, io::ErrorKind::Unsupported);
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    assert!(world.logged("could not name a new instance: "));
    world.stop_clean().await;
}

/// Seconds.
const DAY: f64 = 86_400.0;

/// As after sleep, or when the network corrects a clock.
#[tokio::test(start_paused = true)]
async fn a_date_that_jumps_disturbs_no_job_and_no_wait() {
    let world = Setup::new(Mode::Paused)
        .config("isolation: shared\nmax_runners: 2")
        .start()
        .await;
    let busy = world.until_busy().await;
    world.forge().queue(1);
    let two = |status: &FleetStatus| {
        status
            .records
            .iter()
            .filter(|record| record.phase != VmPhase::Busy)
            .count()
            == 1
    };
    world.until_so("an idle one next to it", two).await;
    let names = world.names();
    for days in [1.0, -30.0, 29.0] {
        world.clock.set_date_by(days * DAY);
        world.passes(5).await;
        assert_eq!(world.names(), names, "{days} days");
    }
    world.forge().finish_job(&busy, true);
    world.until_so("the next one", |_| !world.names().contains(&busy)).await;
    world.stop_clean().await;

    // A wait that began while the date was wrong ends when it is corrected.
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    let refused = ShellResult {
        exit_code: 1,
        ..ShellResult::default()
    };
    world.docker().respond_to("register", refused);
    world.clock.set_date_by(DAY);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_alert("spawn-backoff").await;
    world.clock.set_date_by(-DAY);
    let began = tokio::time::Instant::now();
    let tries = || world.docker().control().count(RuntimeOperation::Provision);
    world.until_so("a third try", |_| tries() == 3).await;
    assert!(began.elapsed() < Duration::from_mins(1), "{:?}", began.elapsed());
    world.stop_clean().await;
}
