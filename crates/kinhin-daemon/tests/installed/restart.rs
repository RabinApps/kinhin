//! Restarting without losing work: `DaemonRestartTests`. The clock is paused, so no wait takes real time.

use std::io::ErrorKind;
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::Clock;
use kinhin_core::paths::Platform;
use kinhin_daemon::{Client, Patience, ServiceError};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use serde_json::{Value, json};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use crate::daemon::{FakeDaemon, Nobody, at_work, client, fleet, measuring, with_tasks};
use crate::world::{World, write};

const DRAIN: Duration = Duration::from_secs(30);
const RESTART: &str = "--user restart kinhin.service";

/// A host with a service.
fn installed(platform: Platform) -> World {
    let world = World::new(platform);
    write(&world.file(), "installed");
    std::fs::create_dir_all(world.paths().support()).unwrap();
    world
}

fn linux() -> World {
    installed(Platform::Linux)
}

fn idle() -> Value {
    fleet(true, false, &["running"])
}

fn booting() -> Value {
    fleet(true, false, &["booting"])
}

async fn restart(
    world: &World,
    daemon: &Arc<FakeDaemon>,
    drain: Option<Duration>,
) -> Result<Option<String>, ServiceError> {
    let cancel = CancellationToken::new();
    world
        .service()
        .restart(&client(daemon), Patience::new(drain), &cancel)
        .await
}

/// What was left for the new daemon: whether it is paused, and stopped.
fn handoff(world: &World) -> Option<(bool, bool)> {
    let text = std::fs::read(world.paths().support().join("restart-handoff.json")).ok()?;
    let handoff: Value = serde_json::from_slice(&text).unwrap();
    assert!(handoff["writtenAt"].as_f64().unwrap() > 0.0);
    Some((
        handoff["paused"].as_bool().unwrap(),
        handoff["stopped"].as_bool().unwrap(),
    ))
}

#[tokio::test(start_paused = true)]
async fn it_drains_and_waits_for_instances_that_are_still_starting() {
    for phase in ["cloning", "booting", "registering"] {
        let world = linux();
        let starting = || Some(fleet(true, false, &["running", phase]));
        let daemon = Arc::new(FakeDaemon::new([starting(), starting(), Some(idle())]));
        let version = restart(&world, &daemon, Some(DRAIN)).await.unwrap();
        assert_eq!(version.as_deref(), Some("9.9.9"));
        assert_eq!(daemon.sent(), ["drain", "drain"], "the drain is renewed while it waits");
        assert_eq!(world.commands(), [RESTART]);
        assert_eq!(handoff(&world), Some((false, false)));
    }
}

#[tokio::test(start_paused = true)]
async fn launchd_restarts_the_agent() {
    let world = installed(Platform::MacOs);
    let daemon = Arc::new(FakeDaemon::new([Some(idle())]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(world.commands(), ["kickstart -k gui/501/com.kinhin.daemon"]);
}

#[tokio::test]
async fn without_a_service_there_is_nothing_to_restart() {
    let world = World::new(Platform::Linux);
    let daemon = Arc::new(FakeDaemon::new([Some(idle())]));
    let error = restart(&world, &daemon, None).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "no daemon is installed — run `kinhin daemon install`"
    );
    assert!(world.commands().is_empty() && daemon.sent().is_empty());
}

#[tokio::test(start_paused = true)]
async fn it_waits_for_the_tasks_that_run() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([2, 2, 1, 0].map(|tasks| Some(with_tasks(tasks)))));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(daemon.sent(), ["drain", "drain", "drain"]);
    assert_eq!(world.commands(), [RESTART]);
    assert!(world.logged("waiting for 1 running task; --force restarts without waiting"));
}

#[tokio::test(start_paused = true)]
async fn a_task_that_outlasts_the_drain_stops_the_restart() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(with_tasks(1))]));
    let error = restart(&world, &daemon, Some(DRAIN)).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "1 task run is still going, so the daemon was not restarted — try again when they end, or `kinhin daemon \
         restart --force` to cancel them"
    );
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert_eq!(daemon.sent().last().unwrap(), "undrain");
    assert!(world.commands().is_empty());
    assert_eq!(handoff(&world), None);
}

#[tokio::test(start_paused = true)]
async fn it_waits_for_work_on_the_machine_and_does_not_cut_it_short() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new(
        [true, true, true, false].map(|is_working| Some(at_work(is_working))),
    ));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(daemon.sent(), ["drain", "drain", "drain"]);
    assert!(world.logged("waiting for this work: making an image; --force cancels it"));

    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(at_work(true))]));
    let error = restart(&world, &daemon, Some(DRAIN)).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "the daemon is still busy with 'making an image', so it was not restarted — try again when that has ended, or \
         `kinhin daemon restart --force` to cancel it"
    );
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert_eq!(daemon.sent().last().unwrap(), "undrain");
    assert!(world.commands().is_empty());

    // The daemon cancels it when it ends.
    restart(&world, &daemon, None).await.unwrap();
    assert_eq!(world.commands(), [RESTART]);
}

#[tokio::test(start_paused = true)]
async fn instances_that_never_come_up_do_not_stop_the_restart() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(booting())]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert!(world.logged("instances are still starting after 30s; restarting anyway"));
    assert_eq!(world.commands(), [RESTART]);
}

#[tokio::test(start_paused = true)]
async fn a_forced_restart_cancels_the_tasks_and_does_not_wait() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(with_tasks(1))]).rejecting(&["cancel_tasks"]));
    let began = Instant::now();
    restart(&world, &daemon, None).await.unwrap();
    assert_eq!(began.elapsed(), Duration::ZERO);
    assert_eq!(daemon.sent(), ["drain", "cancel_tasks"]);
    assert!(world.logged("cancel the running tasks failed: "));

    let daemon = Arc::new(FakeDaemon::new([Some(booting())]));
    restart(&world, &daemon, None).await.unwrap();
    assert!(daemon.sent().is_empty(), "nothing runs that it could lose");
}

#[tokio::test(start_paused = true)]
async fn a_forced_restart_does_not_hand_over_the_pause_of_a_benchmark() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(measuring()), Some(measuring()), Some(idle())]));
    restart(&world, &daemon, None).await.unwrap();
    assert_eq!(daemon.sent(), ["bench_cancel"]);
    assert_eq!(handoff(&world), Some((false, false)));

    // Without --force it is waited for.
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(measuring()), Some(measuring()), Some(idle())]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert!(world.logged("waiting for this work: a benchmark; --force cancels it"));

    // One that hangs does not stop it.
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(measuring())]));
    restart(&world, &daemon, None).await.unwrap();
    assert!(world.logged("the benchmark does not end; restarting anyway"));
    assert_eq!(world.commands(), [RESTART]);

    // The user gives up during a question, or between two.
    for nth in [2, usize::MAX] {
        let (world, cancel) = (linux(), CancellationToken::new());
        let daemon = Arc::new(FakeDaemon::new([Some(measuring())]).giving_up_at(nth, &cancel));
        let (service, address) = (world.service(), client(&daemon));
        let gives_up = async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        };
        let restart = service.restart(&address, Patience::new(None), &cancel);
        let (result, ()) = tokio::join!(restart, gives_up);
        assert_eq!(result.unwrap_err().to_string(), "cancelled");
        assert!(world.commands().is_empty());
    }
}

#[tokio::test(start_paused = true)]
async fn what_the_user_sets_during_the_drain_is_handed_over() {
    let world = linux();
    let stopped = fleet(false, true, &[]);
    let daemon = Arc::new(FakeDaemon::new([Some(booting()), Some(booting()), Some(stopped)]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(handoff(&world), Some((true, true)));
}

#[tokio::test(start_paused = true)]
async fn a_daemon_that_cannot_drain_is_paused_instead() {
    let paused = || Some(fleet(true, true, &[]));
    // The status after the pause shows it, but it is not the user's.
    let world = linux();
    let statuses = [Some(booting()), Some(booting()), paused()];
    let daemon = Arc::new(FakeDaemon::new(statuses).rejecting(&["drain"]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(daemon.sent(), ["drain", "pause"]);
    assert_eq!(handoff(&world), Some((false, false)));

    // One that the user had paused stays so.
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([paused()]).rejecting(&["drain"]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert_eq!(daemon.sent(), ["drain"]);
    assert_eq!(handoff(&world), Some((true, false)));

    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(idle())]).rejecting(&["drain", "pause"]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert!(world.logged("could not pause before the restart: "));
}

#[tokio::test(start_paused = true)]
async fn a_fleet_that_could_not_start_is_not_one_the_user_stopped() {
    let world = linux();
    let mut failed = fleet(false, false, &[]);
    failed["alerts"] = json!([{"source": "startup", "message": "no forge is reachable"}]);
    let daemon = Arc::new(FakeDaemon::new([Some(failed)]));
    restart(&world, &daemon, None).await.unwrap();
    assert_eq!(handoff(&world), Some((false, false)));
}

#[tokio::test(start_paused = true)]
async fn a_restart_that_is_refused_lets_the_fleet_go_on() {
    for (platform, word, stderr, why) in [
        (
            Platform::Linux,
            "restart",
            "no such service\n",
            "systemctl restart failed: no such service",
        ),
        (Platform::Linux, "restart", "", "systemctl restart failed: exit 5"),
        (Platform::MacOs, "kickstart", "", "launchctl kickstart failed: exit 5"),
    ] {
        let world = installed(platform);
        world.runner.on(word, [Reply::fails(5, stderr)]);
        let daemon = Arc::new(FakeDaemon::new([Some(idle())]).rejecting(&["undrain"]));
        let error = restart(&world, &daemon, Some(DRAIN)).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            format!("could not restart the daemon for this build ({why})")
        );
        assert_eq!(daemon.sent(), ["drain", "undrain"]);
        assert!(world.logged("release the drain failed: "));
        assert_eq!((handoff(&world), daemon.pings()), (None, 0));
    }
    for platform in [Platform::Linux, Platform::MacOs] {
        let world = installed(platform);
        for word in ["restart", "kickstart"] {
            world.runner.on(word, [Reply::Missing]);
        }
        let daemon = Arc::new(FakeDaemon::new([Some(idle())]));
        let error = restart(&world, &daemon, None).await.unwrap_err();
        assert!(matches!(error, ServiceError::Command(_)), "{error}");
    }
}

#[tokio::test(start_paused = true)]
async fn a_cancelled_restart_lets_the_fleet_go_on() {
    // While it waits for an instance, and while it waits for an answer.
    for after in [Duration::from_secs(5), Duration::ZERO] {
        let world = linux();
        let daemon = Arc::new(FakeDaemon::new([Some(booting())]));
        let cancel = CancellationToken::new();
        let (service, client) = (world.service(), client(&daemon));
        let restart = service.restart(&client, Patience::new(Some(DRAIN)), &cancel);
        let (result, ()) = tokio::join!(restart, async {
            while daemon.sent().is_empty() {
                tokio::task::yield_now().await;
            }
            tokio::time::sleep(after).await;
            cancel.cancel();
        });
        assert!(matches!(result, Err(ServiceError::Cancelled)));
        assert_eq!(daemon.sent().first().unwrap(), "drain");
        assert_eq!(daemon.sent().last().unwrap(), "undrain");
        assert!(world.commands().is_empty());
        assert_eq!(handoff(&world), None);
    }
}

#[tokio::test(start_paused = true)]
async fn a_restart_that_is_cancelled_before_it_begins_does_nothing() {
    let world = linux();
    let cancel = CancellationToken::new();
    cancel.cancel();
    let nobody = Client::over(Arc::new(Nobody));
    let result = world.service().restart(&nobody, Patience::new(None), &cancel).await;
    let error = result.unwrap_err();
    assert_eq!(
        (error.to_string().as_str(), error.category()),
        ("cancelled", ErrorCategory::Other)
    );
    assert!(world.commands().is_empty());
}

/// Whatever it waits for, a cancel ends that. The numbers count the requests to the daemon.
#[tokio::test(start_paused = true)]
async fn a_daemon_that_hangs_does_not_hold_up_a_cancel() {
    for (request, drain, sent, restarts) in [
        (1, Some(DRAIN), &[][..], 0),
        // The look at what still starts, and the last look before the restart.
        (3, Some(DRAIN), &["drain", "undrain"], 0),
        (4, Some(DRAIN), &["drain", "undrain"], 0),
        // The new daemon's first answer.
        (3, None, &[], 1),
    ] {
        let world = linux();
        let cancel = CancellationToken::new();
        let daemon = Arc::new(FakeDaemon::new([Some(idle())]).giving_up_at(request, &cancel));
        let began = Instant::now();
        let result = world
            .service()
            .restart(&client(&daemon), Patience::new(drain), &cancel)
            .await;
        assert!(matches!(result, Err(ServiceError::Cancelled)), "{request}: {result:?}");
        assert_eq!(
            (daemon.sent(), world.commands().len()),
            (sent.iter().map(ToString::to_string).collect(), restarts)
        );
        assert_eq!(began.elapsed(), Duration::ZERO);
    }
}

/// A new daemon that came up without the handoff could start a fleet that the user stopped.
#[tokio::test(start_paused = true)]
async fn a_cancel_does_not_cut_the_restart_itself_short() {
    let world = linux();
    let cancel = CancellationToken::new();
    let stopped = Arc::new(FakeDaemon::new([Some(fleet(false, false, &[]))]).with_pings([None]));
    let asked = cancel.clone();
    // The last step before the restart.
    world.os.before(Call::Rename, 1, move || asked.cancel());
    let result = world
        .service()
        .restart(&client(&stopped), Patience::new(None), &cancel)
        .await;
    assert!(matches!(result, Err(ServiceError::Cancelled)));
    assert!(world.commands().is_empty(), "it had not begun yet");
    assert_eq!(handoff(&world), None);
}

#[tokio::test(start_paused = true)]
async fn a_daemon_that_is_gone_is_just_started() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([None]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert!(daemon.sent().is_empty());
    assert_eq!((world.commands(), handoff(&world)), (vec![RESTART.to_owned()], None));
    assert!(world.logged("no daemon answers; restarting without a drain ("));
}

#[tokio::test(start_paused = true)]
async fn a_daemon_that_goes_during_the_drain_is_not_waited_for() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(fleet(true, true, &[])), None]));
    restart(&world, &daemon, Some(DRAIN)).await.unwrap();
    assert!(world.logged("lost the daemon while draining: "));
    assert!(world.logged("re-read the fleet before the restart failed: "));
    assert_eq!(handoff(&world), Some((true, false)), "as it was before the drain");
}

#[tokio::test(start_paused = true)]
async fn it_asks_until_the_new_daemon_answers() {
    let world = linux();
    let answer = json!({"pong": true, "version": "2.0.0"});
    let daemon = FakeDaemon::new([Some(idle())]).with_pings([None, None, Some(answer)]);
    let daemon = Arc::new(daemon);
    let version = restart(&world, &daemon, None).await.unwrap();
    assert_eq!((version.as_deref(), daemon.pings()), (Some("2.0.0"), 3));
}

#[tokio::test(start_paused = true)]
async fn a_daemon_that_never_answers_fails_the_restart_with_its_last_error() {
    let advice = "If it cannot read its tokens, run `kinhin auth repair`; `kinhin logs` shows more";
    let says = "the daemon was restarted but did not answer afterwards, so it is not running.";
    let log = "2026-12-12 10:00:00 [error] [daemon] old failure
2026-12-12 10:00:02 [error] [daemon] no access with ghp_0123456789abcdefghijABCDEFGHIJ012345
2026-12-12 10:00:03 [info] [daemon] exiting
";
    for (log, cause) in [
        (None, String::new()),
        (Some("2026-12-12 10:00:03 [info] [daemon] fine\n"), String::new()),
        (Some(log), " The last daemon error: [daemon] no access with ".to_owned()),
    ] {
        let world = linux();
        if let Some(log) = log {
            write(
                &world.paths().logs().join("kinhin.log"),
                &format!("{}{log}", "x\n".repeat(40_000)),
            );
        }
        let daemon = Arc::new(FakeDaemon::new([Some(idle())]).with_pings([None]));
        let error = restart(&world, &daemon, None).await.unwrap_err();
        let text = error.to_string();
        assert!(
            text.starts_with(&format!("{says}{cause}")) && text.ends_with(advice),
            "{text}"
        );
        assert!(
            !text.contains("0123456789abcdef") && !text.contains("old failure"),
            "{text}"
        );
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
}

#[tokio::test(start_paused = true)]
async fn a_cancel_after_the_restart_only_ends_the_wait() {
    let world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(idle())]).with_pings([None]));
    let cancel = CancellationToken::new();
    let (service, client) = (world.service(), client(&daemon));
    let restart = service.restart(&client, Patience::new(None), &cancel);
    let (result, ()) = tokio::join!(restart, async {
        tokio::time::sleep(Duration::from_secs(5)).await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(ServiceError::Cancelled)));
    assert_eq!(world.commands(), [RESTART]);
    assert_eq!(handoff(&world), Some((false, false)), "the new daemon reads it");
}

/// A clock no date can be made of.
pub struct FarFuture;

impl Clock for FarFuture {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(300_000_000_001)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

#[tokio::test(start_paused = true)]
async fn without_a_handoff_there_is_no_restart() {
    let mut world = linux();
    let daemon = Arc::new(FakeDaemon::new([Some(idle())]));
    world.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    // Nor does it matter when nothing can be cleaned up.
    world.os.fail(Call::RemoveFile, 2, ErrorKind::PermissionDenied);
    let error = restart(&world, &daemon, Some(DRAIN)).await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("could not hand the fleet over to the new daemon: ")
    );
    assert_eq!(error.category(), ErrorCategory::Other);
    assert!(world.logged("could not remove the restart handoff: "));

    world.clock = Arc::new(FarFuture);
    let error = restart(&world, &daemon, Some(DRAIN)).await.unwrap_err();
    assert!(matches!(error, ServiceError::Handoff(_)), "{error}");
    assert!(world.commands().is_empty());
    assert_eq!(daemon.sent(), ["drain", "undrain", "drain", "undrain"]);
}
