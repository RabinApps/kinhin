//! Problems are noticed, repaired or shown. `FleetEngineHealingTests`, and what `HealingAgentTests` says about carrying
//! out.

use std::io;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceState, RuntimeHealth, RuntimeId, VmPhase};
use kinhin_fleet::healing::{
    Event, Evidence, HealingTimings, Outcome, Remediation, RemediationKind, SignalKind, Source,
};
use kinhin_fleet::{ActionError, FleetStatus};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::sleep;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    a_detached_account_is_attached_again,
    a_missing_token_is_left_to_the_user,
    a_missing_agent_is_installed_once_the_user_agrees,
    what_was_found_before_a_repair_does_not_count_after_it,
    an_installation_that_fails_is_reported,
    a_stop_interrupts_an_installation,
    a_stop_does_not_wait_for_a_check,
    the_health_of_a_runtime_explains_its_failures,
    a_model_chooses_what_to_do,
    a_model_that_is_only_sure_of_itself_needs_approval,
    a_model_cannot_choose_what_is_not_allowed,
    a_model_that_fails_leaves_the_problem_to_the_user,
    a_model_that_is_not_ready_is_not_asked,
    a_stop_does_not_wait_for_a_model,
    a_problem_without_a_possible_repair_is_shown,
    a_full_disk_is_left_to_the_user,
    what_tart_pulled_goes_first_when_the_disk_is_full,
    old_downloads_of_toolchains_go_when_the_disk_is_full,
    a_look_that_breaks_down_is_followed_by_the_next,
    a_recycled_instance_is_recorded,
    the_journal_outlives_the_engine,
    a_journal_that_cannot_be_read_is_set_aside,
    a_journal_that_cannot_be_written_stops_nothing,
    nothing_is_approved_while_the_fleet_is_stopped,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

/// Healing is on. With real time it looks every few milliseconds and does something at once.
pub fn setup(mode: Mode) -> Setup {
    let mut setup = Setup::new(mode).config(SHARED).quick(|timings| {
        let millis = Duration::from_millis;
        timings.healing = HealingTimings {
            interval: millis(5),
            cooldown: millis(20),
            age_percent: 0,
            advisor_recheck: millis(1),
            probe: millis(1),
        };
        timings.sweep = millis(5);
        timings.unwatched = millis(10);
    });
    setup.healing = "enabled: true";
    // The engine's own attempts would come first.
    setup.timings.retry = Duration::from_hours(40);
    setup.timings.max_retry = Duration::from_hours(40);
    setup
}

fn with_advisor(mode: Mode) -> Setup {
    let mut setup = setup(mode);
    setup.has_advisor = true;
    setup
}

pub fn failure() -> FakeError {
    FakeError::new("down")
}

impl World {
    pub fn events(&self) -> Vec<Event> {
        self.engine.healing().events
    }

    /// Waits for an event about `kind` that is as far as `outcome`. Returns the newest.
    pub async fn until_event(&self, kind: SignalKind, outcome: Outcome) -> Event {
        let find = || {
            let mut events = self.events().into_iter();
            events.find(|event| event.signal.kind == kind && event.outcome == outcome)
        };
        self.until_so(&format!("{kind:?} {outcome:?}"), |_| find().is_some())
            .await;
        find().unwrap()
    }

    fn fail_queue(&self) {
        let control = self.forge().control();
        control.fail_always(ForgeOperation::QueuedJobs, || failure().into());
    }
}

/// `testRetryForgeAttach…`: a first failure uses up one try, not the problem.
async fn a_detached_account_is_attached_again(mode: Mode) {
    let world = setup(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .build();
    world.connector.failures.lock().unwrap().insert("other", 2);
    world.engine.start().await.unwrap();
    let failed = world.until_event(SignalKind::AccountDetached, Outcome::Failed).await;
    assert_eq!(failed.detail, "account other is still detached");
    let event = world.until_event(SignalKind::AccountDetached, Outcome::Succeeded).await;
    assert_eq!(event.detail, "re-attached account other");
    assert_eq!(event.signal.subject.unwrap(), "other");
    assert_eq!(world.engine.status().forges.len(), 2);
    world
        .until_so("no alert", |_| world.alert("account:other").is_none())
        .await;
    world.stop_clean().await;
}

async fn a_missing_token_is_left_to_the_user(mode: Mode) {
    let world = setup(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .build();
    *world.connector.tokenless.lock().unwrap() = Some("other");
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::Credentials, Outcome::Surfaced).await;
    assert!(event.detail.ends_with("— store a new token with `kinhin auth set`"));
    assert_eq!(world.alert("healing"), None, "nothing waits for approval");

    world.engine.dismiss_healing(&event.id).await.unwrap();
    let again = world.engine.dismiss_healing(&event.id).await.unwrap_err();
    let expected = format!("healing event {} is dismissed, not waiting on you", event.id);
    assert_eq!(again.to_string(), expected);
    world.passes(3).await;
    let about = |event: &Event| event.signal.kind == SignalKind::Credentials;
    let outcomes: Vec<_> = world
        .events()
        .into_iter()
        .filter(about)
        .map(|event| event.outcome)
        .collect();
    assert_eq!(outcomes, [Outcome::Dismissed]);
    world.engine.stop().await;
}

async fn a_missing_agent_is_installed_once_the_user_agrees(mode: Mode) {
    let world = setup(mode).build();
    world.repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    assert_eq!(event.detail, "install host needs approval: no agent");
    let alert = world.until_alert("healing").await;
    assert_eq!(alert, "1 fix needs approval — run `kinhin heal`");
    let status = world.engine.status().healing;
    assert!(status.enabled && status.automatic);
    assert_eq!((status.advisor, status.events.len()), (None, 1));
    world.passes(2).await;
    assert_eq!(
        world.repairs.installs.load(Ordering::SeqCst),
        0,
        "not before the user agrees"
    );

    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Succeeded).await;
    assert_eq!(event.detail, "installed gitea-runner 1.0");
    world.until_so("no alert", |_| world.alert("healing").is_none()).await;
    world.passes(3).await;
    assert_eq!(world.repairs.installs.load(Ordering::SeqCst), 1);
    assert_eq!(world.events().len(), 1, "the setup is looked at again, and is fine");
    world.stop_clean().await;
}

/// A look at the setup that takes long is overtaken by the repair. What it says then is no new problem.
async fn what_was_found_before_a_repair_does_not_count_after_it(mode: Mode) {
    let world = setup(mode).build();
    let repairs = &world.repairs;
    repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    repairs.is_late.store(true, Ordering::SeqCst);
    let is_waiting = |_: &FleetStatus| !repairs.is_late.load(Ordering::SeqCst);
    world.until_so("a look that takes long", is_waiting).await;
    world.engine.approve_healing(&event.id).await.unwrap();
    world.until_event(SignalKind::SetupCheck, Outcome::Succeeded).await;
    // Long enough for the next try.
    sleep(Duration::from_millis(40)).await;
    let checks = repairs.checks.load(Ordering::SeqCst);
    repairs.late.notify_one();
    let has_looked = |_: &FleetStatus| repairs.checks.load(Ordering::SeqCst) > checks;
    world.until_so("the next look", has_looked).await;
    world.passes(3).await;
    assert_eq!(repairs.installs.load(Ordering::SeqCst), 1);
    assert_eq!(world.events().len(), 1);
    world.stop_clean().await;
}

async fn an_installation_that_fails_is_reported(mode: Mode) {
    for (problem, expected) in [("no space", "no space"), ("panic", "panicked")] {
        let world = setup(mode).build();
        world.repairs.lacks_agent.store(true, Ordering::SeqCst);
        *world.repairs.problem.lock().unwrap() = Some(problem);
        world.engine.start().await.unwrap();
        let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
        world.engine.approve_healing(&event.id).await.unwrap();
        let event = world.until_event(SignalKind::SetupCheck, Outcome::Failed).await;
        assert!(event.detail.contains(expected), "{}", event.detail);
        // It is offered again.
        world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
        world.stop_clean().await;
    }
}

/// `HealingAgentTests.testStopCancelsAnApprovedFixStillRunning`
async fn a_stop_interrupts_an_installation(mode: Mode) {
    let world = setup(mode).build();
    world.repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.repairs.is_held.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    world.engine.approve_healing(&event.id).await.unwrap();
    let installs = || world.repairs.installs.load(Ordering::SeqCst);
    world.until_so("it installs", |_| installs() == 1).await;
    world.passes(2).await;
    world.engine.stop().await;
    let events = world.events();
    assert_eq!(events.len(), 1);
    assert_eq!(events[0].outcome, Outcome::Failed);
    assert_eq!(events[0].detail, "interrupted (the engine stopped)");
}

async fn a_stop_does_not_wait_for_a_check(mode: Mode) {
    let world = setup(mode).build();
    world.repairs.is_stuck.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let checks = || world.repairs.checks.load(Ordering::SeqCst);
    world.until_so("it checks", |_| checks() == 1).await;
    world.engine.stop().await;
    assert!(world.events().is_empty());
}

/// `testSpawnFailures…` with `probeHealth`.
async fn the_health_of_a_runtime_explains_its_failures(mode: Mode) {
    let missing = RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    };
    for (health, evidence) in [
        (RuntimeHealth::Ready, None),
        (RuntimeHealth::TimedOut("slow".to_owned()), None),
        (
            RuntimeHealth::Broken("no answer".to_owned()),
            Some(Evidence::RuntimeBroken),
        ),
        (missing, Some(Evidence::RuntimeMissing)),
    ] {
        let world = setup(mode).start().await;
        world.docker().set_health(health);
        let control = world.docker().control();
        control.fail_always(RuntimeOperation::Provision, || failure().into());
        world.forge().queue(1);
        let event = world.until_event(SignalKind::SpawnFailures, Outcome::Surfaced).await;
        assert_eq!(event.signal.evidence, evidence);
        assert_eq!(event.signal.subject.as_deref(), Some(RuntimeId::Docker.as_str()));
        assert!(event.signal.detail.starts_with("docker runners failed to start "));
        world.passes(3).await;
        world.stop_clean().await;
    }
}

async fn a_model_chooses_what_to_do(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.advisor.choose("retry_forge_attach", false);
    world.fail_queue();
    let event = world.until_event(SignalKind::QueueUnreadable, Outcome::Succeeded).await;
    assert_eq!(event.source, Source::Advisor);
    assert_eq!(event.detail, "account main was attached already; nothing was changed");
    let explanation = event.explanation.unwrap();
    assert!(explanation.starts_with("the forge flapped"));
    assert!(!explanation.contains("ghp_abc"), "{explanation}");
    let event = world.until_event(SignalKind::QueueUnreadable, Outcome::Surfaced).await;
    assert!(
        event
            .detail
            .starts_with("ollama:small chose re-attach account main, which ran,")
    );
    assert_eq!(world.engine.healing().advisor.unwrap(), "ollama:small");

    let requests = world.advisor.requests();
    assert_eq!(requests.len(), 1, "once for each problem");
    assert_eq!(requests[0].candidates.len(), 1);
    let line = "warn engine: could not fetch the queue of account 'main': down";
    assert!(requests[0].context.contains(line), "{}", requests[0].context);
    world.stop_clean().await;
}

async fn a_model_that_is_only_sure_of_itself_needs_approval(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.advisor.choose("retry_forge_attach", true);
    world.fail_queue();
    world.until_event(SignalKind::QueueUnreadable, Outcome::Pending).await;
    world.stop_clean().await;
}

async fn a_model_cannot_choose_what_is_not_allowed(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.advisor.choose("run_shell_command", false);
    world.fail_queue();
    let event = world.until_event(SignalKind::QueueUnreadable, Outcome::Surfaced).await;
    assert_eq!((event.source, event.remediation), (Source::Advisor, None));
    assert!(world.logged(
        "ollama:small picked 'run_shell_command', which is not an allowed fix for queue_unreadable:main; ignored"
    ));
    world.stop_clean().await;
}

async fn a_model_that_fails_leaves_the_problem_to_the_user(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.fail_queue();
    let event = world.until_event(SignalKind::QueueUnreadable, Outcome::Surfaced).await;
    assert_eq!((event.source, event.detail.as_str()), (Source::Advisor, "down"));
    assert!(world.logged("ollama:small gave no advice: the model is confused"));
    world.stop_clean().await;
}

async fn a_model_that_is_not_ready_is_not_asked(mode: Mode) {
    let world = with_advisor(mode).build();
    world.advisor.is_ready.store(false, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.fail_queue();
    let event = world.until_event(SignalKind::QueueUnreadable, Outcome::Surfaced).await;
    assert_eq!(event.source, Source::Playbook);
    assert_eq!(world.engine.status().healing.advisor, None);
    assert!(world.advisor.requests().is_empty());

    world.advisor.is_ready.store(true, Ordering::SeqCst);
    let is_shown = |status: &FleetStatus| status.healing.advisor.is_some();
    world.until_so("it is ready", is_shown).await;
    world.engine.stop().await;
    assert_eq!(world.engine.status().healing.advisor, None, "nobody is asked any more");
}

async fn a_stop_does_not_wait_for_a_model(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.advisor.is_held.store(true, Ordering::SeqCst);
    world.fail_queue();
    let is_asked = || !world.advisor.requests().is_empty();
    world.until_so("it is asked", |_| is_asked()).await;
    world.passes(2).await;
    world.stop_clean().await;
    assert!(world.events().is_empty());
}

async fn a_problem_without_a_possible_repair_is_shown(mode: Mode) {
    let world = with_advisor(mode).start().await;
    world.advisor.choose("prune_images", false);
    // The engine's passes break down.
    world.disk_gb.store(u32::MAX, Ordering::SeqCst);
    world.forge().queue(1);
    let event = world.until_event(SignalKind::ReconcileFailing, Outcome::Surfaced).await;
    // The only repairs for it are none this engine can carry out, so nobody is asked.
    assert_eq!(event.source, Source::Playbook);
    assert!(world.advisor.requests().is_empty());
    world.engine.stop().await;
}

async fn a_full_disk_is_left_to_the_user(mode: Mode) {
    let world = setup(mode)
        .config("isolation: shared\nmax_runners: 1\nreserve: {disk_gb: 20}\ndisk_gb: 10")
        .build();
    world.disk_gb.store(5, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let event = world.until_event(SignalKind::DiskPressure, Outcome::Surfaced).await;
    assert_eq!(event.source, Source::Playbook);
    assert!(world.docker().control().subjects(RuntimeOperation::Teardown).is_empty());
    world.engine.stop().await;
}

async fn what_tart_pulled_goes_first_when_the_disk_is_full(mode: Mode) {
    for is_pulling in [false, true] {
        let world = setup(mode)
            .config("isolation: shared\nmax_runners: 1\nreserve: {disk_gb: 20}\ndisk_gb: 10")
            .tart("tart_cache: {max_gb: 20}\nruntimes: {default: tart}")
            .build();
        world.repairs.is_pulling.store(is_pulling, Ordering::SeqCst);
        world.disk_gb.store(5, Ordering::SeqCst);
        world.engine.start().await.unwrap();
        world.forge().queue(1);
        let (outcome, detail) = if is_pulling {
            (Outcome::Expired, "deferred: a pull is under way")
        } else {
            (Outcome::Succeeded, "pruned Tart's OCI cache")
        };
        let event = world.until_event(SignalKind::DiskPressure, outcome).await;
        let fix = Remediation::new(RemediationKind::PruneTartCache, None);
        assert_eq!((event.remediation, event.detail.as_str()), (Some(fix), detail));
        assert!(world.repairs.prunes.load(Ordering::SeqCst) > 0);
        world.engine.stop().await;
    }
}

async fn old_downloads_of_toolchains_go_when_the_disk_is_full(mode: Mode) {
    const CACHED: &str = "runtimes: {default: tart}\nprojects: [{pattern: acme/api, share_cache: true}]";
    const KEPT: &str = "runtimes: {default: tart}\nprojects: [{pattern: acme/api, share_cache: true}]\ntoolchain_cache: \
                        {auto_prune: false, max_age_days: 5, max_gb: 5}";
    for (vms, is_done) in [(CACHED, true), (KEPT, false)] {
        let world = setup(mode)
            .config("isolation: shared\nmax_runners: 1\nreserve: {disk_gb: 20}\ndisk_gb: 10")
            .tart(vms)
            .build();
        world.disk_gb.store(5, Ordering::SeqCst);
        world.engine.start().await.unwrap();
        world.forge().queue(1);
        let outcome = if is_done { Outcome::Succeeded } else { Outcome::Surfaced };
        let event = world.until_event(SignalKind::DiskPressure, outcome).await;
        let fix = is_done.then(|| Remediation::new(RemediationKind::PruneToolchainCache, None));
        assert_eq!(event.remediation, fix);
        assert_eq!(event.detail == "pruned the toolchain cache", is_done);
        world.engine.stop().await;
    }
}

async fn a_look_that_breaks_down_is_followed_by_the_next(mode: Mode) {
    let world = setup(mode).build();
    world.repairs.panics.store(true, Ordering::SeqCst);
    world.repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    assert!(world.logged("looking for problems failed: "));
    world.stop_clean().await;
}

/// `UnwatchedRecordSweepTests`, for the journal.
async fn a_recycled_instance_is_recorded(mode: Mode) {
    for (state, what, evidence) in [
        (
            InstanceState::Stopped,
            "was stopped outside kinhin",
            Some(Evidence::InstanceStopped),
        ),
        (InstanceState::Gone, "no longer exists", None),
    ] {
        let world = setup(mode).build();
        world.leave(VmPhase::Booting, |_| {});
        let world = world.restarted();
        let control = world.forge().control();
        control.fail_always(ForgeOperation::Runners, || failure().into());
        world.engine.start().await.unwrap();
        world.until_alert("adoption").await;
        world.docker().set_state(&old(), state);
        let event = world.until_event(SignalKind::InstanceGone, Outcome::Succeeded).await;
        assert_eq!(event.signal.detail, format!("instance {OLD} {what}"));
        assert_eq!(event.signal.evidence, evidence);
        assert_eq!(event.remediation.unwrap().kind, RemediationKind::RecycleInstance);
        world.engine.stop().await;
    }
}

/// `HealingAgentTests.testAStoppedAgentWritesNothingAndARestartTakesTheFileOver`
async fn the_journal_outlives_the_engine(mode: Mode) {
    let world = setup(mode).build();
    world.repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    world.engine.detach().await;
    assert_eq!(world.events()[0].outcome, Outcome::Expired, "nobody would carry it out");
    let world = world.restarted();
    let events = world.events();
    assert_eq!((events.len(), &events[0].id), (1, &event.id));
    assert_eq!(events[0].outcome, Outcome::Expired);
    world.engine.start().await.unwrap();
    world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    assert_eq!(world.events().len(), 2);
    world.stop_clean().await;
}

async fn a_journal_that_cannot_be_read_is_set_aside(mode: Mode) {
    let world = setup(mode).build();
    let file = world.folder.path().join("healing.json");
    std::fs::write(&file, "nonsense").unwrap();
    // One that cannot be moved either is only told about.
    world.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    let world = world.restarted();
    assert!(file.exists());
    let world = world.restarted();
    assert!(!file.exists());
    assert!(world.events().is_empty());
    let names = std::fs::read_dir(world.folder.path()).unwrap();
    let names: Vec<_> = names.map(|entry| entry.unwrap().file_name()).collect();
    let is_kept = |name: &std::ffi::OsString| name.to_string_lossy().starts_with("healing.json.corrupt-");
    assert!(names.iter().any(is_kept), "{names:?}");
}

async fn a_journal_that_cannot_be_written_stops_nothing(mode: Mode) {
    let world = setup(mode).start().await;
    let blocked = world.folder.path().join("healing.json");
    // The journal is read before the first look.
    let has_looked = || world.repairs.checks.load(Ordering::SeqCst) > 0;
    world.until_so("a look", |_| has_looked()).await;
    assert!(!blocked.exists(), "nothing happened yet");
    std::fs::create_dir_all(blocked.join("in the way")).unwrap();
    world.fail_queue();
    world.until_event(SignalKind::QueueUnreadable, Outcome::Surfaced).await;
    world
        .until_so("a warning", |_| world.logged("could not save the healing journal: "))
        .await;
    world.stop_clean().await;
}

async fn nothing_is_approved_while_the_fleet_is_stopped(mode: Mode) {
    let world = setup(mode).build();
    let refused = world.engine.approve_healing("h-1").await.unwrap_err();
    assert!(matches!(refused, ActionError::HealingStopped));
    world.engine.start().await.unwrap();
    let unknown = world.engine.approve_healing("h-1").await.unwrap_err();
    let expected = "'h-1' is not a healing event — see `kinhin heal` for the open ones";
    assert_eq!(unknown.to_string(), expected);
    world.stop_clean().await;
}

/// `testAStuckTeardownIsSurfaced`: after ten minutes, with the way out.
#[tokio::test(start_paused = true)]
async fn an_instance_that_cannot_be_removed_is_shown() {
    let world = setup(Mode::Paused).start().await;
    let control = world.docker().control();
    world.forge().queue(1);
    let id = world.until_one(VmPhase::Ready).await;
    control.fail_always(RuntimeOperation::Teardown, || failure().into());
    world.forge().queue(0);
    let event = world.until_event(SignalKind::TeardownStuck, Outcome::Surfaced).await;
    let start = format!("instance {id} could not be removed: teardown failed: down — kinhin cannot remove {id};");
    assert!(event.detail.starts_with(&start), "{}", event.detail);
    world.engine.stop().await;
}
