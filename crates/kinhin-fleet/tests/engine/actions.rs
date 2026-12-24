//! What a client asks for: deleting, draining, new tokens, pins. `DrainTests`, `QueuePinTests` and
//! `DaemonRestartTests`.

use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{CategorizedError, ErrorCategory, ForgeId, Secret, VmPhase};
use kinhin_fleet::{ActionError, FleetStatus};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::sleep;

use crate::control::end;
use crate::forge::TestForge;
use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_deleted_instance_is_gone_with_its_runner,
    an_instance_that_is_being_removed_can_be_deleted_again,
    a_delete_that_fails_is_tried_again,
    a_recovered_instance_can_be_deleted_before_it_is_taken_over,
    an_instance_can_be_deleted_while_the_pass_asks_about_it,
    a_delete_while_the_engine_stops_is_done_by_the_stop,
    a_drain_holds_new_instances_back,
    a_drain_can_begin_and_end_during_a_pass,
    a_new_token_serves_the_instances_that_run,
    a_refused_token_changes_nothing,
    a_new_token_wins_over_the_retry_of_the_old_one,
    a_stop_waits_for_a_new_token,
    a_pinned_job_is_listed_first,
    a_pin_outlasts_an_outage_but_not_its_job,
    only_a_forge_that_can_requeues_and_skips,
    the_stamp_is_there_while_instances_may_run,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

fn token(text: &str) -> Secret<String> {
    Secret::new(text.to_owned())
}

fn text(result: Result<(), ActionError>) -> String {
    result.unwrap_err().to_string()
}

fn pinned(world: &World) -> Vec<String> {
    let jobs = world.engine.status().queued_jobs.into_iter();
    jobs.filter(|job| job.pinned).map(|job| job.id).collect()
}

async fn a_deleted_instance_is_gone_with_its_runner(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    for unknown in ["kinhin-1-00000000", "", "*", "../x"] {
        let error = world.engine.delete_vm(unknown).await.unwrap_err();
        assert_eq!(error.to_string(), format!("'{unknown}' is not a VM managed by kinhin"));
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
    world.engine.delete_vm(&name).await.unwrap();
    assert!(!world.names().contains(&name));
    assert!(world.logged(&format!("manual delete of {name}")));
    assert!(world.logged("deleting instance (manual delete)"));
    let again = text(world.engine.delete_vm(&name).await);
    assert_eq!(again, format!("'{name}' is not a VM managed by kinhin"));
    world.stop_clean().await;
}

async fn an_instance_that_is_being_removed_can_be_deleted_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    // Nothing takes its place, whose teardown would be held too.
    world.engine.drain(Duration::MAX);
    world.runtime.teardowns.are_held.store(true, Ordering::SeqCst);
    let (engine, id) = (Arc::clone(&world.engine), name.clone());
    let first = tokio::spawn(async move { engine.delete_vm(&id).await });
    let running = &world.runtime.teardowns.running;
    world
        .until_so("a teardown", |_| running.load(Ordering::SeqCst) == 1)
        .await;
    assert_eq!(world.engine.status().records[0].phase, VmPhase::Deleting);
    world.engine.delete_vm(&name).await.unwrap();
    assert!(!first.is_finished());
    world.runtime.teardowns.are_held.store(false, Ordering::SeqCst);
    world.runtime.teardowns.release.notify_one();
    first.await.unwrap().unwrap();
    assert_eq!(world.runtime.teardowns.most.load(Ordering::SeqCst), 1);
    world.stop_clean().await;
}

async fn a_delete_that_fails_is_tried_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    let failure = || FakeError::new("docker is busy").into();
    world.docker().control().fail_next(RuntimeOperation::Teardown, failure);
    world.engine.delete_vm(&name).await.unwrap();
    assert!(world.logged("teardown failed; will retry: docker is busy"));
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

/// The pass that takes it over has asked the forge about it when the delete comes.
async fn a_recovered_instance_can_be_deleted_before_it_is_taken_over(mode: Mode) {
    for teardown_fails in [false, true] {
        let world = Setup::new(mode).config(SHARED).build();
        world.leave(VmPhase::Registering, |_| {});
        world.forge().set_runner(OLD, true, true);
        let world = world.restarted();
        let mut call = world.forge().control().park_next(ForgeOperation::Runners);
        world.engine.start().await.unwrap();
        call.reached().await;
        if teardown_fails {
            let failure = || FakeError::new("docker is busy").into();
            world.docker().control().fail_next(RuntimeOperation::Teardown, failure);
        }
        world.engine.delete_vm(OLD).await.unwrap();
        call.release();
        world.until_phase(VmPhase::Ready, 0).await;
        world.passes(1).await;
        assert_eq!(world.docker().control().count(RuntimeOperation::Provision), 0);
        assert!(!world.logged("lifecycle"), "nothing drove it");
        world.stop_clean().await;
    }
}

/// The pass finds its runner at work, which must not hide that it is being removed: nothing would do that again.
async fn an_instance_can_be_deleted_while_the_pass_asks_about_it(mode: Mode) {
    let mut setup = Setup::new(mode).config(SHARED);
    // It looks once. After that only the pass asks for the runners.
    setup.timings.watch = Duration::from_hours(5);
    let world = setup.start().await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let control = world.forge().control();
    // Said after the first look.
    let has_looked = |_: &FleetStatus| world.logged("streaming live step output");
    world.until_so("the watch", has_looked).await;
    let mut call = control.park_next(ForgeOperation::Runners);
    world.forge().queue(0);
    world.engine.poll_now();
    call.reached().await;
    let failure = || FakeError::new("docker is busy").into();
    world.docker().control().fail_next(RuntimeOperation::Teardown, failure);
    world.engine.delete_vm(&name).await.unwrap();
    world.forge().set_runner(&name, true, true);
    call.release();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("keeping: its runner took a job since the pass began"));
    world.stop_clean().await;
}

async fn a_delete_while_the_engine_stops_is_done_by_the_stop(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    world.runtime.teardowns.are_held.store(true, Ordering::SeqCst);
    let engine = Arc::clone(&world.engine);
    let stopped = tokio::spawn(async move { engine.stop().await });
    let running = &world.runtime.teardowns.running;
    world
        .until_so("a teardown", |_| running.load(Ordering::SeqCst) == 1)
        .await;
    let mut deleted = Box::pin(world.engine.delete_vm(&name));
    assert!(futures_poll(&mut deleted).await.is_none(), "it waits for the stop");
    world.runtime.teardowns.are_held.store(false, Ordering::SeqCst);
    world.runtime.teardowns.release.notify_one();
    deleted.await.unwrap();
    stopped.await.unwrap();
    assert!(!world.logged("manual delete"));
    world.assert_nothing_left().await;
}

/// What `future` answers when it is asked once.
async fn futures_poll<F: Future + Unpin>(future: &mut F) -> Option<F::Output> {
    tokio::select! {
        biased;
        output = future => Some(output),
        () = std::future::ready(()) => None,
    }
}

async fn a_drain_holds_new_instances_back(mode: Mode) {
    let lease = Duration::from_mins(5);
    let world = Setup::new(mode).config(SHARED).start().await;
    world.engine.drain(lease);
    world.engine.drain(lease);
    world.forge().queue(1);
    world.passes(2).await;
    let status = world.engine.status();
    assert!(status.draining && !status.paused);
    assert_eq!((status.queue_depth, status.desired), (1, 1));
    assert_eq!(status.records, []);
    let begins = "draining (no new VMs while a restart is due)";
    let logged = || {
        let entries = world.log.recent(5_000);
        entries.iter().filter(|entry| entry.message == begins).count()
    };
    assert_eq!(logged(), 1, "a renewal says nothing new");

    world.engine.undrain();
    assert!(!world.engine.status().draining);
    assert!(world.logged("drain lifted"));
    let name = world.until_one(VmPhase::Ready).await;

    // The instances that are there go on, and a resume ends the drain too.
    world.engine.pause();
    world.engine.drain(lease);
    assert_eq!(logged(), 2);
    assert_eq!(world.names(), [name]);
    world.engine.resume();
    let status = world.engine.status();
    assert!(!status.draining && !status.paused);

    // Nobody has to lift it.
    world.engine.drain(Duration::from_millis(20));
    world.until_so("the end of the lease", |status| !status.draining).await;
    world.engine.drain(Duration::MAX);
    assert!(world.engine.status().draining);
    world.stop_clean().await;
}

async fn a_drain_can_begin_and_end_during_a_pass(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.passes(1).await;
    let mut call = world.forge().control().park_next(ForgeOperation::RunningJobs);
    world.forge().queue(1);
    world.engine.poll_now();
    call.reached().await;
    world.engine.drain(Duration::from_hours(100));
    call.release();
    world.passes(1).await;
    assert_eq!(world.names(), [""; 0]);

    let mut call = world.forge().control().park_next(ForgeOperation::RunningJobs);
    world.engine.poll_now();
    call.reached().await;
    let lease = Duration::from_millis(20);
    world.engine.drain(lease);
    sleep(lease * 2).await;
    call.release();
    world.until_one(VmPhase::Ready).await;
    assert!(!world.logged("drain lifted"));
    world.stop_clean().await;
}

/// The old token is worth nothing any more, and the instance has to be watched to the end of its job.
async fn a_new_token_serves_the_instances_that_run(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    let refused = || FakeError::auth("the token was revoked").into();
    world.forge().control().fail_always(ForgeOperation::Runners, refused);
    let renewed = Arc::new(TestForge::new("main", "acme/api"));
    renewed.set_runner(&name, true, true);
    let forges = [("main", Arc::clone(&renewed))];
    *world.connector.renewed.lock().unwrap() = forges.into();

    world.engine.replace_token("main", token("new")).await.unwrap();
    assert_eq!(*world.connector.tokens.lock().unwrap(), ["new"]);
    // Its watch asks the new forge, and sees the runner there.
    let is_watched = |_: &FleetStatus| renewed.control().count(ForgeOperation::Runners) > 3;
    world.until_so("a watch with the new token", is_watched).await;
    assert_eq!(world.names(), [name.as_str()], "it stays");
    renewed.remove_runner(&name);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (jobs finished)"));
    world.engine.stop().await;

    let unknown = world.engine.replace_token("nobody", token("x")).await;
    unknown.unwrap();
    assert!(world.logged("token replaced for unknown account 'nobody' — ignoring"));
    assert_eq!(world.connector.tokens.lock().unwrap().len(), 1);
}

async fn a_refused_token_changes_nothing(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    world.connector.failures.lock().unwrap().insert("main", 1);
    let error = world.engine.replace_token("main", token("bad")).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Auth);
    let expected = "account 'main': the token was refused";
    assert_eq!(error.to_string(), expected);
    assert_eq!(world.alert("account:main").as_deref(), Some(expected));
    assert_eq!(world.engine.status().forges.len(), 1);

    world.connector.panics.store(true, Ordering::SeqCst);
    let error = world.engine.replace_token("main", token("odd")).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    world.connector.has_no_tokens.store(true, Ordering::SeqCst);
    let error = world.engine.replace_token("main", token("none")).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Auth);
    world.connector.has_no_tokens.store(false, Ordering::SeqCst);

    world.engine.replace_token("main", token("good")).await.unwrap();
    assert_eq!(world.alert("account:main"), None);
    assert_eq!(world.names(), [name]);
    world.stop_clean().await;
}

async fn a_new_token_wins_over_the_retry_of_the_old_one(mode: Mode) {
    for retry_fails in [true, false] {
        let world = Setup::new(mode)
            .accounts(&[("main", "acme/api"), ("other", "acme/web")])
            .config(SHARED)
            .build();
        let fail = |times| {
            let mut failures = world.connector.failures.lock().unwrap();
            failures.insert("other", times);
        };
        fail(usize::MAX);
        world.engine.start().await.unwrap();
        world.engine.drain(Duration::MAX);
        assert!(world.alert("account:other").is_some());
        world.connector.is_held.store(true, Ordering::SeqCst);
        let is_held = &world.connector.is_held;
        world.until_so("a retry", |_| !is_held.load(Ordering::SeqCst)).await;
        fail(0);

        let renewed = Arc::new(TestForge::new("other", "acme/web"));
        renewed.queue(3);
        *world.connector.renewed.lock().unwrap() = [("other", renewed)].into();
        world.engine.replace_token("other", token("new")).await.unwrap();
        assert_eq!(world.alert("account:other"), None);

        fail(usize::from(retry_fails));
        // One line for the attempt: that it failed, or that it attached the account.
        let attempts = || {
            let entries = world.log.recent(5_000);
            let outcomes = ["account 'other': the token was refused", "account 'other' attached"];
            let is_outcome = |text: &str| outcomes.iter().any(|outcome| text.starts_with(outcome));
            entries.iter().filter(|entry| is_outcome(&entry.message)).count()
        };
        let before = attempts();
        world.connector.release.notify_one();
        world.until_so("the end of the retry", |_| attempts() > before).await;
        world
            .until_so("no alert", |_| world.alert("account:other").is_none())
            .await;
        let has_new = |status: &FleetStatus| status.queue_by_forge.get("other") == Some(&3);
        world.until_so("the queue of the new forge", has_new).await;
        world.passes(1).await;
        assert!(has_new(&world.engine.status()));
        world.stop_clean().await;
    }
}

async fn a_stop_waits_for_a_new_token(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.connector.is_held.store(true, Ordering::SeqCst);
    let engine = Arc::clone(&world.engine);
    let replaced = tokio::spawn(async move { engine.replace_token("main", token("new")).await });
    world.connector.reached.notified().await;
    let stopped = end(&world, true).await;
    world.connector.release.notify_one();
    replaced.await.unwrap().unwrap();
    stopped.await;
    assert!(!world.engine.status().running);
    world.assert_nothing_left().await;
}

/// `QueuePinTests.testPinMovesTheJobToTheTopAndSurvivesThePass`,
/// `testUnpinClearsThePinAndIsQuietWhenNothingIsPinned`
async fn a_pinned_job_is_listed_first(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    // No instance takes part in this.
    world.engine.drain(Duration::MAX);
    world.forge().queue(3);
    world.until_so("a queue", |status| status.queued_jobs.len() == 3).await;
    let engine = &world.engine;
    engine.pin_job("main#2").unwrap();
    assert_eq!(pinned(&world), ["main#2"], "at once");
    let first = engine.status().queued_jobs.remove(0);
    assert_eq!((first.id.as_str(), first.position), ("main#2", 3));
    assert!(world.logged("pinned queued job main#2 (job 2) to run next on docker"));
    world.passes(2).await;
    assert_eq!(pinned(&world), ["main#2"]);

    engine.pin_job("main#0").unwrap();
    engine.pin_job_at("main#1", 0).unwrap();
    assert_eq!(pinned(&world), ["main#1", "main#2", "main#0"]);
    engine.pin_job_at("main#0", -5).unwrap();
    engine.pin_job_at("main#1", i64::MAX).unwrap();
    assert_eq!(pinned(&world), ["main#0", "main#2", "main#1"]);

    engine.unpin_job("main#2").unwrap();
    engine.unpin_job("never pinned").unwrap();
    assert_eq!(pinned(&world), ["main#0", "main#1"]);
    let expected = |id: &str| {
        format!("no queued job '{id}': it may have already started (run `kinhin queue` for the current list)")
    };
    for id in ["main#", "", "nope"] {
        assert_eq!(text(engine.pin_job(id)), expected(id));
    }
    for id in ["main#", ""] {
        assert_eq!(text(engine.unpin_job(id)), expected(id));
    }
    world.stop_clean().await;
}

/// `QueuePinTests.testPinSurvivesAnUnreadableQueue`, `testPinIsDroppedWhenTheJobLeavesTheQueue`,
/// `testManyPinsPastTheCapKeepTheCapAndEveryRuntimeInPriority`
async fn a_pin_outlasts_an_outage_but_not_its_job(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED)
        .start()
        .await;
    // No instance takes part in this.
    world.engine.drain(Duration::MAX);
    world.account("main").queue(1);
    world.account("other").queue(201);
    world.until_so("a queue", |status| status.queue_depth == 202).await;
    assert_eq!(world.engine.status().queued_jobs.len(), 200);
    world.engine.pin_job("other#5").unwrap();

    let control = world.account("other").control();
    let mut fails = control.park_next(ForgeOperation::QueuedJobs);
    world.engine.poll_now();
    fails.reached().await;
    let mut next = control.park_next(ForgeOperation::QueuedJobs);
    fails.release_with(FakeError::new("down").into());
    world.engine.poll_now();
    next.reached().await;
    assert_eq!(world.engine.status().queued_jobs.len(), 1, "an outage");
    next.release();
    world.until_so("the pin again", |_| pinned(&world) == ["other#5"]).await;
    assert_eq!(world.engine.status().queued_jobs.len(), 200);

    world.account("other").queue(2);
    world.until_so("a short queue", |status| status.queue_depth == 3).await;
    assert_eq!(pinned(&world), [""; 0]);
    world.account("other").queue(201);
    world.until_so("a long queue", |status| status.queue_depth == 202).await;
    assert_eq!(pinned(&world), [""; 0], "it was forgotten");
    world.stop_clean().await;
}

/// As in Swift, only for the account that is named like the forge.
async fn only_a_forge_that_can_requeues_and_skips(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("gitea", "acme/api")])
        .config(SHARED)
        .start()
        .await;
    for (forge, name) in [(ForgeId::Gitea, "Gitea"), (ForgeId::GitHub, "GitHub")] {
        let expected = format!("no queue implementation for {name}");
        let error = world.engine.requeue_queued_jobs(forge).await.unwrap_err();
        assert_eq!(error.category(), ErrorCategory::Runtime);
        assert_eq!(error.to_string(), expected);
        assert_eq!(text(world.engine.skip_queued_jobs(forge).await), expected);
    }
    world.forge().has_queue_actions.store(true, Ordering::SeqCst);
    world.engine.requeue_queued_jobs(ForgeId::Gitea).await.unwrap();
    world.engine.skip_queued_jobs(ForgeId::Gitea).await.unwrap();
    assert_eq!(world.forge().queue_actions_done(), ["requeue", "skip"]);
    let error = world.engine.requeue_queued_jobs(ForgeId::Gitea).await.unwrap_err();
    assert_eq!(error.to_string(), "the forge is busy");
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert_eq!(
        text(world.engine.skip_queued_jobs(ForgeId::Gitea).await),
        "the forge is busy"
    );
    world.stop_clean().await;
}

async fn the_stamp_is_there_while_instances_may_run(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.connector.failures.lock().unwrap().insert("main", 1);
    world.engine.start().await.unwrap_err();
    assert!(!world.run_stamp().ran_this_boot(), "nothing was started");
    world.engine.start().await.unwrap();
    assert!(world.run_stamp().ran_this_boot());
    world.leave(VmPhase::Busy, |_| {});
    world.engine.detach().await;
    assert!(
        world.run_stamp().ran_this_boot(),
        "the instances are left to the next one"
    );

    let world = world.restarted();
    world.forge().set_runner(OLD, true, true);
    world.engine.start().await.unwrap();
    assert!(world.run_stamp().ran_this_boot());
    world.stop_clean().await;
    assert!(!world.run_stamp().ran_this_boot());
}
