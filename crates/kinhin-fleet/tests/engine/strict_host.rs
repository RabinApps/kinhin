//! `isolation: strict` with jobs on the machine itself: they can read the credential of their runner, so it must be good
//! for one job. `OneJobRunnerTests` for what the engine does.

use std::sync::atomic::Ordering;

use kinhin_domain::{InstanceState, IsolationMode, RuntimeId, ShellResult, VmPhase};

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    no_runner_starts_until_the_server_holds_it_to_one_job,
    an_older_server_ends_the_runners_that_wait,
    the_server_is_asked_again_before_a_runner_registers,
    a_registration_that_was_not_for_one_job_refuses_the_server,
    a_job_that_no_list_showed_ends_its_runner,
    an_adopted_runner_ends_its_job_and_gets_no_other,
    a_strict_server_nobody_else_reaches_is_served_on_the_machine,
);

/// One workflow runs on the machine itself, the others in strict containers.
const STRICT: &str = "isolation: strict\nmax_runners: 3\nruntimes: {routes: [{pattern: acme/api@Deploy, runtime: host, \
                      consent: true, isolation: none}]}";

fn runtime(world: &World) -> Option<RuntimeId> {
    world.engine.status().records[0].runtime_id()
}

async fn until_empty(world: &World) {
    world.until_so("nothing", |status| status.records.is_empty()).await;
}

/// The one runner on the machine itself.
async fn until_host(world: &World) -> String {
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.forge().queue_named(&["Deploy"]);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(runtime(world), Some(RuntimeId::Host));
    name
}

async fn no_runner_starts_until_the_server_holds_it_to_one_job(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).start().await;
    for (is_limited, why) in [
        (None, "kinhin could not read this server's release"),
        (Some(false), "this server cannot limit a runner to one job"),
    ] {
        world.forge().fake().set_limited_to_one_job(is_limited);
        world.forge().queue_named(&["Deploy", "Build"]);
        let name = world.until_one(VmPhase::Ready).await;
        world.passes(3).await;
        assert_eq!(world.names(), [name]);
        assert_eq!(world.on_host().await, [""; 0], "{is_limited:?}");
        let alert = world.alert("isolation").unwrap();
        assert!(
            alert.starts_with("isolation: strict refuses accounts.main on host; jobs that need strict wait there"),
            "{alert}"
        );
        assert!(world.logged(&format!("accounts.main on host: isolation: strict refuses this: {why}")));
        assert!(world.alert("spawn-backoff").is_none());
        world.forge().queue(0);
        // A list from before can still start another one for the job.
        world.passes(3).await;
        // It may have ended already, because there is nothing left to do.
        if let Some(name) = world.names().first() {
            world.forge().finish_job(name, true);
        }
        until_empty(&world).await;
    }
    until_host(&world).await;
    world.until_so("no alert", |_| world.alert("isolation").is_none()).await;
    world.stop_clean().await;
}

/// The runner that waits would let its next job keep the credential. One that works goes on: its job has it already.
async fn an_older_server_ends_the_runners_that_wait(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).start().await;
    let busy = until_host(&world).await;
    world.forge().take_job(&busy);
    world.until_one(VmPhase::Busy).await;
    world.forge().queue_named(&["Deploy"]);
    let is_second =
        |status: &kinhin_fleet::FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Ready);
    world.until_so("a second one", is_second).await;

    world.forge().fake().set_limited_to_one_job(Some(false));
    world
        .until_so("only the one that works", |status| status.records.len() == 1)
        .await;
    world.passes(2).await;
    assert_eq!(world.names(), [busy.as_str()]);
    assert_eq!(world.on_host().await, [busy.as_str()]);
    world.forge().finish_job(&busy, true);
    until_empty(&world).await;
    world.passes(2).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

async fn the_server_is_asked_again_before_a_runner_registers(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    // Its next answer about its release is another one.
    world.forge().is_downgraded.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue_named(&["Deploy"]);
    world.until_alert("isolation").await;
    // Either its own lifecycle fails, or the engine sees the refusal first and removes it.
    until_empty(&world).await;
    assert_eq!(world.host.fake.scripts(), [""; 0]);
    assert_eq!(world.forge().runner_names(), [""; 0]);
    world.stop_clean().await;
}

async fn a_registration_that_was_not_for_one_job_refuses_the_server(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).build();
    world.host.fake.respond_to(
        "register ",
        ShellResult {
            exit_code: 1,
            stdout: String::new(),
            stderr: "kinhin: isolation: strict starts no runner here: this server ignores --ephemeral".to_owned(),
        },
    );
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue_named(&["Deploy"]);
    world.until_alert("isolation").await;
    // The registration task writes this mark before it fails, but a sweep on another thread can remove the instance
    // first, so wait for the mark itself rather than assume an empty fleet means it was written.
    let marked = |_: &_| world.folder.path().join("one-job-unenforced/main").exists();
    world.until_so("the unenforced server is marked", marked).await;
    until_empty(&world).await;
    world.passes(2).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

/// The server removes such a runner with its job. Both can happen between two looks.
async fn a_job_that_no_list_showed_ends_its_runner(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).build();
    world.host.registers.store(false, Ordering::SeqCst);
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue_named(&["Deploy"]);
    let is_over = |_: &kinhin_fleet::FleetStatus| world.logged("deleting instance (jobs finished)");
    world.until_so("a job that is over", is_over).await;
    world.forge().queue(0);
    until_empty(&world).await;
    // The server said nothing about the job, so another runner can have started for it.
    let modes = world.host.modes.lock().unwrap().clone();
    assert!(modes.iter().all(|mode| *mode == IsolationMode::Strict), "{modes:?}");
    world.stop_clean().await;
}

async fn an_adopted_runner_ends_its_job_and_gets_no_other(mode: Mode) {
    let world = Setup::new(mode).config(STRICT).build();
    for phase in [VmPhase::Busy, VmPhase::Ready] {
        let is_busy = phase == VmPhase::Busy;
        world.leave(phase, |record| {
            record.set_runtime_id(Some(RuntimeId::Host));
            record.isolation = None;
        });
        world.docker().set_state(&old(), InstanceState::Gone);
        world.host.fake.set_state(&old(), InstanceState::Running);
        world.forge().set_runner(OLD, true, is_busy);
        world.engine.start().await.unwrap();
        if is_busy {
            world.passes(3).await;
            assert_eq!(world.names(), [OLD]);
            world.forge().finish_job(OLD, false);
        }
        until_empty(&world).await;
        world.stop_clean().await;
    }
    assert!(world.logged("isolation: built with less than its jobs need"));
}

/// A strict container only has the public internet. The machine itself reaches the server.
async fn a_strict_server_nobody_else_reaches_is_served_on_the_machine(mode: Mode) {
    let world = Setup::new(mode).private().config(STRICT).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue_named(&["Build", "Deploy"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(world.names().len(), 1);
    assert_eq!(runtime(&world), Some(RuntimeId::Host));
    let alert = world.alert("isolation").unwrap();
    assert!(
        alert.starts_with("isolation: strict refuses accounts.main on docker;"),
        "{alert}"
    );
    world.stop_clean().await;
}
