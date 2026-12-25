use std::io;
use std::sync::Mutex;

use kinhin_config::TaskConcurrency;
use kinhin_testkit::os::Call;

use super::*;
use crate::tasks::samples::{Bench, Script, hourly, lines, task};
use crate::tasks::{PendingRun, RunStatus, RunTrigger};

struct Source(Mutex<Result<Vec<Task>, String>>);

impl TaskSource for Source {
    fn load(&self) -> Result<Vec<Task>, String> {
        self.0.lock().unwrap().clone()
    }
}

/// A daemon that runs.
struct Daemon {
    bench: Bench,
    source: Arc<Source>,
    scheduler: Scheduler,
    cancel: CancellationToken,
    work: JoinHandle<()>,
}

impl Daemon {
    fn start(bench: Bench, tasks: &[Task]) -> Self {
        let source = Arc::new(Source(Mutex::new(Ok(tasks.to_vec()))));
        let (scheduler, schedule) = Scheduler::new(bench.runner.clone(), source.clone());
        let cancel = CancellationToken::new();
        let work = tokio::spawn(schedule.run(cancel.clone()));
        Self {
            bench,
            source,
            scheduler,
            cancel,
            work,
        }
    }

    async fn stop(self) -> Bench {
        self.cancel.cancel();
        self.work.await.unwrap();
        self.bench
    }

    /// The runs of `t`, newest first.
    fn runs(&self) -> Vec<(RunTrigger, RunStatus)> {
        runs(&self.bench)
    }
}

fn runs(bench: &Bench) -> Vec<(RunTrigger, RunStatus)> {
    let runs = bench.runner.store.history("t");
    runs.iter().map(|run| (run.trigger, run.status)).collect()
}

fn holds() -> Script {
    Script {
        holds: true,
        ..Script::default()
    }
}

/// Lets the daemon go on for a while. The time is that of tokio, which jumps when nothing is left to do.
async fn pass_time(seconds: u64) {
    sleep(Duration::from_secs(seconds)).await;
}

const DONE: (RunTrigger, RunStatus) = (RunTrigger::Schedule, RunStatus::Succeeded);

#[tokio::test(start_paused = true)]
async fn tasks_run_when_they_are_due() {
    let prints = Script {
        prints: vec!["ok\n".to_owned()],
        ..Script::default()
    };
    let daemon = Daemon::start(Bench::new([prints]), &[hourly("t")]);
    pass_time(3 * 3_600 + 60).await;
    assert_eq!(daemon.runs(), [DONE; 3]);
    let states = daemon.bench.runner.store.states();
    let state = states.get("t").unwrap();
    let next = state.next_run.unwrap().timestamp().to_iso8601();
    assert_eq!(
        (next.as_str(), state.last_status),
        ("2026-06-10T16:00:00Z", Some(RunStatus::Succeeded))
    );
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_task_runs_at_once_when_the_user_asks() {
    let daemon = Daemon::start(Bench::new([holds()]), &[task("t")]);
    daemon.scheduler.run_now("t").await.unwrap();
    assert_eq!(daemon.scheduler.running(), 1);
    let again = daemon.scheduler.run_now("t").await;
    assert_eq!(again, Err(RunRefusal::AlreadyRunning("t".to_owned())));
    let unknown = daemon.scheduler.run_now("nope").await;
    assert_eq!(unknown, Err(RunRefusal::UnknownTask("nope".to_owned())));
    pass_time(10).await;
    let run = daemon.bench.runner.store.run("t", None).unwrap();
    assert_eq!(run.status, RunStatus::Running);
    assert!(!daemon.scheduler.cancel("nope"));
    assert!(daemon.scheduler.cancel(&run.id));
    pass_time(10).await;
    assert_eq!(daemon.scheduler.running(), 0);
    assert_eq!(daemon.runs(), [(RunTrigger::Manual, RunStatus::Cancelled)]);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_request_on_the_disk_waits_for_the_end_of_a_drain() {
    let daemon = Daemon::start(Bench::new([]), &[task("t")]);
    let lease = Duration::from_mins(1);
    assert!(!daemon.scheduler.is_draining());
    daemon.scheduler.drain(lease);
    assert!(daemon.scheduler.is_draining());
    let store = daemon.bench.runner.store.clone();
    let now = daemon.bench.runner.clock.wall().into();
    store.request_run("t", now).unwrap();
    pass_time(20).await;
    assert_eq!(daemon.runs(), []);
    daemon.scheduler.undrain();
    assert!(!daemon.scheduler.is_draining());
    pass_time(10).await;
    assert_eq!(daemon.runs(), [(RunTrigger::Manual, RunStatus::Succeeded)]);

    // One that nobody renews ends by itself.
    daemon.scheduler.drain(lease);
    daemon.scheduler.run_now("t").await.unwrap();
    pass_time(30).await;
    assert_eq!(daemon.runs().len(), 1);
    assert_eq!(store.waiting().len(), 1);
    pass_time(60).await;
    assert_eq!(daemon.runs().len(), 2);
    assert_eq!(store.waiting().len(), 0);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn the_end_of_the_daemon_stops_every_run_and_keeps_what_waits() {
    let queue = Task {
        concurrency: TaskConcurrency::Queue,
        ..task("t")
    };
    let daemon = Daemon::start(Bench::new([holds()]), &[queue]);
    daemon.scheduler.run_now("t").await.unwrap();
    daemon.scheduler.run_now("t").await.unwrap();
    let scheduler = daemon.scheduler.clone();
    let bench = daemon.stop().await;
    assert_eq!(runs(&bench), [(RunTrigger::Manual, RunStatus::Cancelled)]);
    assert_eq!(bench.runner.store.waiting().get("t").map(Vec::len), Some(1));
    let states = bench.runner.store.states();
    assert_eq!(states.get("t").unwrap().last_status, Some(RunStatus::Cancelled));
    assert_eq!(scheduler.run_now("t").await, Err(RunRefusal::Stopping));
}

#[tokio::test(start_paused = true)]
async fn all_runs_are_cancelled_and_waited_for() {
    let overlapping = Task {
        concurrency: TaskConcurrency::Allow,
        ..task("t")
    };
    let daemon = Daemon::start(Bench::new([holds()]), &[overlapping]);
    daemon.scheduler.run_now("t").await.unwrap();
    daemon.scheduler.run_now("t").await.unwrap();
    pass_time(1).await;
    assert_eq!(daemon.scheduler.running(), 2);
    daemon.scheduler.cancel_all(Duration::from_secs(15)).await;
    assert_eq!(daemon.scheduler.running(), 0);
    assert_eq!(daemon.runs(), [(RunTrigger::Manual, RunStatus::Cancelled); 2]);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn alerts_come_and_go_with_the_last_run() {
    let fails = Script {
        code: 1,
        ..Script::default()
    };
    let daemon = Daemon::start(Bench::new([fails, Script::default()]), &[task("t")]);
    let mut alerts = daemon.scheduler.alerts();
    daemon.scheduler.run_now("t").await.unwrap();
    let raised = alerts.wait_for(|alerts| !alerts.is_empty()).await.unwrap().clone();
    let messages: Vec<_> = raised.iter().map(|alert| alert.message.as_str()).collect();
    assert_eq!(messages, ["task t: exited with code 1"]);
    daemon.scheduler.run_now("t").await.unwrap();
    assert!(alerts.wait_for(Vec::is_empty).await.is_ok());
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_config_that_cannot_be_used_is_logged_once() {
    let daemon = Daemon::start(Bench::new([]), &[hourly("t")]);
    pass_time(10).await;
    *daemon.source.0.lock().unwrap() = Err("tasks[0].run is required".to_owned());
    pass_time(3_600).await;
    assert_eq!(daemon.runs(), [DONE]);
    let warning = "the task list is unusable, keeping the last good one: tasks[0].run is required";
    assert_eq!(lines(&daemon.bench.runner.log), [warning]);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn missed_runs_are_written_down_and_requests_for_nothing_are_logged() {
    let daemon = Daemon::start(Bench::new([]), &[hourly("t")]);
    pass_time(10).await;
    let store = daemon.bench.runner.store.clone();
    let now = daemon.bench.runner.clock.wall().into();
    store.request_run("ghost", now).unwrap();
    daemon.bench.clock.set("2026-06-10T15:30:00Z");
    pass_time(10).await;
    assert_eq!(daemon.runs(), [(RunTrigger::Schedule, RunStatus::Missed)]);
    let warning = "ignoring a request to run unknown task 'ghost'";
    assert_eq!(lines(&daemon.bench.runner.log), [warning]);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn what_dead_processes_left_is_cleared_up_every_minute() {
    let bench = Bench::new([]);
    let reason = crate::tasks::RunReason::Cancelled {};
    bench.runner.note("t", by_hand(), RunStatus::Running, reason).await;
    let daemon = Daemon::start(bench, &[]);
    pass_time(130).await;
    assert_eq!(*daemon.bench.executor.sweeps.lock().unwrap(), 3);
    assert_eq!(daemon.runs(), [(RunTrigger::Manual, RunStatus::Failed)]);
    daemon.stop().await;
}

const fn by_hand() -> PendingRun {
    PendingRun {
        trigger: RunTrigger::Manual,
        scheduled_for: None,
    }
}

#[tokio::test(start_paused = true)]
async fn a_run_that_breaks_off_does_not_block_its_task() {
    let breaks = Script {
        prints: vec!["PANIC".to_owned()],
        ..Script::default()
    };
    let daemon = Daemon::start(Bench::new([breaks, Script::default()]), &[task("t")]);
    daemon.scheduler.run_now("t").await.unwrap();
    pass_time(10).await;
    daemon.scheduler.run_now("t").await.unwrap();
    pass_time(60).await;
    let manual = |status| (RunTrigger::Manual, status);
    assert_eq!(daemon.runs(), [manual(RunStatus::Succeeded), manual(RunStatus::Failed)]);
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn what_could_not_be_saved_is_saved_with_the_next_pass() {
    let bench = Bench::new([]);
    let store = bench.runner.store.clone();
    store.set_enabled("other", false).unwrap();
    bench.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    bench.os.fail(Call::Rename, 2, io::ErrorKind::PermissionDenied);
    let daemon = Daemon::start(bench, &[hourly("t")]);
    daemon.scheduler.drain(Duration::from_mins(1));
    daemon.scheduler.run_now("t").await.unwrap();
    assert_eq!(store.states().len() * store.waiting().len(), 0);
    pass_time(10).await;
    assert_eq!((store.states().len(), store.waiting().len()), (1, 1));
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_check_runs_beside_its_task_and_leaves_its_times_alone() {
    let prints = Script {
        prints: vec!["KINHIN_CHECK run=started\nhello\n".to_owned()],
        ..Script::default()
    };
    let daemon = Daemon::start(Bench::new([holds(), prints]), &[task("t")]);
    daemon.scheduler.run_now("t").await.unwrap();
    pass_time(1).await;
    let given = BTreeMap::from([("item".to_owned(), Secret::new("typed".to_owned()))]);
    let secret = kinhin_config::TaskSecret {
        keychain: "item".to_owned(),
        in_environment: true,
    };
    let checked = Task {
        secrets: BTreeMap::from([("TOKEN".to_owned(), secret)]),
        ..task("t")
    };
    let id = daemon.scheduler.check(checked, given).await.unwrap();
    assert_eq!(daemon.scheduler.running(), 2);
    assert_eq!(daemon.scheduler.check_progress(&id), CheckProgress::Running);
    let mut running = daemon.scheduler.running.clone();
    running.wait_for(|all| all.len() == 1).await.unwrap();
    let report = format!("{:?}", daemon.scheduler.check_progress(&id));
    assert!(
        report.starts_with("Done(") && report.contains("run=started\\nhello\""),
        "{report}"
    );
    assert_eq!(daemon.scheduler.check_progress("nope"), CheckProgress::Unknown);
    let typed = daemon
        .bench
        .executor
        .attempts
        .lock()
        .unwrap()
        .last()
        .map(|attempt| attempt.secrets.len());
    assert_eq!(typed, Some(1));
    // The task itself is still at its first run.
    let again = daemon.scheduler.run_now("t").await;
    assert_eq!(again, Err(RunRefusal::AlreadyRunning("t".to_owned())));
    daemon.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_check_can_be_stopped_and_can_break_off() {
    let breaks = Script {
        prints: vec!["PANIC".to_owned()],
        ..Script::default()
    };
    let daemon = Daemon::start(Bench::new([holds(), breaks]), &[]);
    let id = daemon.scheduler.check(task("new"), BTreeMap::new()).await.unwrap();
    assert!(daemon.scheduler.cancel(&id));
    pass_time(1).await;
    let report = format!("{:?}", daemon.scheduler.check_progress(&id));
    assert!(report.contains("run_status: Cancelled"), "{report}");

    let id = daemon.scheduler.check(task("new"), BTreeMap::new()).await.unwrap();
    pass_time(1).await;
    assert_eq!(daemon.scheduler.check_progress(&id), CheckProgress::Unknown);
    let scheduler = daemon.scheduler.clone();
    daemon.stop().await;
    assert_eq!(
        scheduler.check(task("new"), BTreeMap::new()).await,
        Err(RunRefusal::Stopping)
    );
}

#[tokio::test(start_paused = true)]
async fn no_check_starts_during_a_drain() {
    let daemon = Daemon::start(Bench::new([]), &[]);
    daemon.scheduler.drain(Duration::from_mins(1));
    let refused = daemon.scheduler.check(task("new"), BTreeMap::new()).await;
    assert_eq!(refused, Err(RunRefusal::Stopping));
    daemon.stop().await;
}
