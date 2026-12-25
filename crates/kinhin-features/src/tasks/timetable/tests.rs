use super::*;
use crate::tasks::samples::{date, hourly, redactor, task};

/// The timetable of a daemon, with what it asked for.
struct World {
    table: Timetable,
    disabled: BTreeSet<String>,
    is_draining: bool,
    /// The runs that go on.
    started: Vec<(String, PendingRun)>,
    /// How the others did not take place.
    noted: Vec<(RunStatus, String)>,
    warnings: Vec<String>,
}

impl World {
    fn new(tasks: &[Task]) -> Self {
        Self::after(Timetable::default(), tasks)
    }

    /// The next daemon, which reads what the last one saved.
    fn after(last: Timetable, tasks: &[Task]) -> Self {
        let mut table = Timetable::new(last.states, last.waiting);
        table.set_tasks(Some(tasks.to_vec()));
        Self {
            table,
            disabled: BTreeSet::new(),
            is_draining: false,
            started: Vec::new(),
            noted: Vec::new(),
            warnings: Vec::new(),
        }
    }

    fn moment(&self, time: &str) -> Moment {
        Moment {
            now: date(&format!("2026-06-10T{time}Z")),
            disabled: self.disabled.clone(),
            is_draining: self.is_draining,
        }
    }

    fn take(&mut self, steps: Vec<Step>) {
        for step in steps {
            match step {
                Step::Start { task, run } => self.started.push((task.name, run)),
                Step::Note { status, reason, .. } => self.noted.push((status, reason.describe())),
                Step::Warn(text) => self.warnings.push(text),
            }
        }
    }

    fn pass(&mut self, time: &str) {
        self.pass_with(time, &[]);
    }

    fn pass_with(&mut self, time: &str, requests: &[&str]) {
        let requests: Vec<String> = requests.iter().map(ToString::to_string).collect();
        let steps = self.table.pass(&self.moment(time), &requests);
        self.take(steps);
    }

    /// Ends a run of `t`, and looks what is next.
    fn end(&mut self, time: &str, status: RunStatus, reason: Option<RunReason>) {
        let ended = self.moment(time).now.into();
        let run = RunRecord {
            id: "0a1b2c3d".to_owned(),
            task: "t".to_owned(),
            trigger: RunTrigger::Schedule,
            scheduled_for: None,
            started_at: ended,
            ended_at: Some(ended),
            status,
            attempts: 1,
            exit_code: None,
            reason,
            waiting_for: None,
            artifacts: Vec::new(),
        };
        self.table.finished("t", Some(&run));
        self.pass(time);
    }

    fn succeed(&mut self, time: &str) {
        self.end(time, RunStatus::Succeeded, None);
    }

    /// When `t` runs next.
    fn next(&self) -> String {
        let next = self.table.states.get("t").and_then(|state| state.next_run);
        next.unwrap().timestamp().to_iso8601()
    }

    /// What started the runs so far, and when they were due, which is empty for one by hand.
    fn runs(&self) -> Vec<(RunTrigger, String)> {
        let text = |slot: Iso8601Date| slot.timestamp().to_iso8601();
        let slot = |run: &PendingRun| run.scheduled_for.map(text).unwrap_or_default();
        self.started.iter().map(|(_, run)| (run.trigger, slot(run))).collect()
    }

    fn alerts(&self) -> Vec<String> {
        let alerts = self.table.alerts(&self.disabled, &*redactor());
        alerts
            .iter()
            .map(|alert| format!("{} {}", alert.source, alert.message))
            .collect()
    }
}

fn slot(hour: &str) -> String {
    format!("2026-06-10T{hour}:00:00Z")
}

fn with(concurrency: TaskConcurrency, missed: MissedRuns) -> Task {
    Task {
        concurrency,
        missed,
        ..hourly("t")
    }
}

/// A run started at 13:00, and it is 14:00.
fn two_slots(concurrency: TaskConcurrency) -> World {
    let mut world = World::new(&[with(concurrency, MissedRuns::Skip)]);
    world.pass("12:00:00");
    world.pass("13:00:01");
    world.pass("14:00:01");
    world
}

#[test]
fn a_task_runs_when_it_is_due_and_is_then_due_again() {
    let mut world = World::new(&[hourly("t"), task("by-hand")]);
    world.pass("12:00:00");
    assert_eq!(
        (world.started.len(), world.next()),
        (0, "2026-06-10T13:00:00Z".to_owned())
    );
    world.pass("13:00:03");
    assert_eq!(world.runs(), [(RunTrigger::Schedule, slot("13"))]);
    world.succeed("13:01:00");
    assert_eq!(world.next(), "2026-06-10T14:00:00Z");
    let state = world.table.states().get("t").unwrap();
    assert_eq!(state.last_status, Some(RunStatus::Succeeded));
    assert_eq!(state.last_success_at, state.last_run_at);
    assert_eq!(state.last_run_id.as_deref(), Some("0a1b2c3d"));
}

#[test]
fn it_waits_at_most_five_seconds_and_at_least_one() {
    let mut world = World::new(&[task("by-hand")]);
    assert_eq!(world.table.pause(date("2026-06-10T12:00:00Z")), LONGEST_PAUSE);
    world = World::new(&[hourly("t")]);
    assert_eq!(world.table.pause(date("2026-06-10T12:00:00Z")), LONGEST_PAUSE);
    world.pass("12:00:00");
    for (time, seconds) in [("12:00:00", 5), ("12:59:58", 2), ("13:00:00", 1), ("13:00:09", 1)] {
        let pause = world.table.pause(world.moment(time).now);
        assert_eq!(pause, Duration::from_secs(seconds));
    }
}

#[test]
fn a_changed_schedule_counts_from_now() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    let changed = Task {
        schedule: Some(TaskSchedule::Every(7_200)),
        ..task("t")
    };
    world = World::after(world.table, &[changed]);
    world.pass("13:30:00");
    assert_eq!(
        (world.started.len(), world.next()),
        (0, "2026-06-10T15:30:00Z".to_owned())
    );
}

#[test]
fn a_task_that_is_switched_off_leaves_no_trace() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    world.disabled.insert("t".to_owned());
    world.pass("13:00:03");
    world.pass("17:30:00");
    assert_eq!((world.started.len(), world.noted.len()), (0, 0));
    assert_eq!(world.next(), "2026-06-10T18:00:00Z");
    world.disabled.clear();
    world.pass("18:00:03");
    assert_eq!(world.runs(), [(RunTrigger::Schedule, slot("18"))]);
}

#[test]
fn runs_that_a_sleeping_machine_missed_are_counted_or_made_up_for_once() {
    for (missed, runs, noted) in [
        (MissedRuns::Skip, vec![], 1),
        (MissedRuns::RunOnce, vec![(RunTrigger::CatchUp, slot("13"))], 0),
    ] {
        let tasks = [with(TaskConcurrency::Forbid, missed)];
        let mut world = World::new(&tasks);
        world.pass("12:00:00");
        world = World::after(world.table, &tasks);
        world.pass("15:30:00");
        world.pass("15:30:05");
        assert_eq!((world.runs(), world.noted.len()), (runs, noted));
        assert_eq!(world.next(), "2026-06-10T16:00:00Z");
    }
}

#[test]
fn missed_runs_are_noted_and_raise_an_alert() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    world.pass("15:30:00");
    let (status, reason) = world.noted.first().unwrap();
    assert_eq!(*status, RunStatus::Missed);
    assert!(reason.contains("missed 3 scheduled runs"), "{reason}");
    assert_eq!(world.alerts(), [format!("task:t task t: {reason}")]);
}

#[test]
fn a_run_less_than_two_minutes_late_was_not_missed() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    world.pass("13:01:30");
    assert_eq!(world.runs(), [(RunTrigger::Schedule, slot("13"))]);
}

#[test]
fn a_task_that_is_due_more_often_than_it_is_looked_at_does_not_fall_behind() {
    let often = Task {
        schedule: Some(TaskSchedule::Every(60)),
        concurrency: TaskConcurrency::Allow,
        ..task("t")
    };
    let mut world = World::new(&[often]);
    world.pass("12:00:00");
    world.pass("12:02:30");
    assert_eq!(
        (world.started.len(), world.next()),
        (1, "2026-06-10T12:03:30Z".to_owned())
    );
}

#[test]
fn a_clock_that_was_set_back_a_long_way_does_not_stop_a_task() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("20:10:00");
    world.pass("12:10:00");
    assert_eq!(
        (world.started.len(), world.next()),
        (0, "2026-06-10T13:00:00Z".to_owned())
    );
}

#[test]
fn a_clock_that_was_set_back_a_little_does_not_run_a_task_twice() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    world.pass("13:00:01");
    world.succeed("13:00:02");
    world.pass("12:59:30");
    world.pass("13:00:02");
    assert_eq!(
        (world.started.len(), world.next()),
        (1, "2026-06-10T14:00:00Z".to_owned())
    );
}

#[test]
fn a_task_that_must_not_overlap_leaves_out_a_run() {
    let mut world = two_slots(TaskConcurrency::Forbid);
    let (status, reason) = world.noted.first().unwrap();
    assert_eq!(*status, RunStatus::Skipped);
    assert!(reason.contains("concurrency: forbid"), "{reason}");
    world.succeed("14:10:00");
    world.pass("14:10:05");
    assert_eq!(world.started.len(), 1);
}

#[test]
fn a_task_that_queues_runs_when_the_one_before_has_ended() {
    let mut world = two_slots(TaskConcurrency::Queue);
    assert_eq!(world.started.len(), 1);
    world.succeed("14:10:00");
    assert_eq!(world.runs().last(), Some(&(RunTrigger::Schedule, slot("14"))));
    assert!(world.table.waiting().is_empty());
}

#[test]
fn a_run_that_another_process_kept_out_changes_nothing_that_is_known() {
    let mut world = two_slots(TaskConcurrency::Queue);
    world.end("14:10:00", RunStatus::Skipped, None);
    assert_eq!(world.table.states().get("t").unwrap().last_status, None);
    assert_eq!(world.started.len(), 2);
    world.table.finished("t", None);
    assert_eq!(world.table.states().get("t").unwrap().last_status, None);
    assert!(!world.table.is_running("t"));
}

#[test]
fn a_task_that_is_switched_off_keeps_only_the_waiting_runs_the_user_asked_for() {
    let mut world = two_slots(TaskConcurrency::Queue);
    let steps = world.table.run_now("t", &world.moment("14:00:02")).unwrap();
    assert_eq!(steps, None);
    world.disabled.insert("t".to_owned());
    world.succeed("14:10:00");
    assert_eq!(world.runs().last(), Some(&(RunTrigger::Manual, String::new())));
    world.succeed("14:20:00");
    assert_eq!(world.started.len(), 2);
}

#[test]
fn a_task_that_may_overlap_starts_beside_itself() {
    let mut world = two_slots(TaskConcurrency::Allow);
    assert_eq!(world.started.len(), 2);
    world.succeed("14:10:00");
    assert!(world.table.is_running("t"));
    world.succeed("14:20:00");
    assert!(!world.table.is_running("t"));
}

#[test]
fn only_ten_runs_wait() {
    let queue = Task {
        concurrency: TaskConcurrency::Queue,
        ..task("t")
    };
    let mut world = World::new(&[queue]);
    world.pass_with("12:00:00", &["t"; 13]);
    assert_eq!((world.started.len(), world.noted.len()), (1, 2));
    assert_eq!(world.table.waiting().get("t").map(Vec::len), Some(10));
}

#[test]
fn a_drain_keeps_a_run_for_the_next_daemon() {
    let tasks = [hourly("t")];
    let mut world = World::new(&tasks);
    world.pass("12:00:00");
    world.is_draining = true;
    world.pass("13:00:03");
    world.pass("14:00:03");
    // One run is kept, not one for each time.
    assert_eq!((world.started.len(), world.noted.len()), (0, 1));
    world = World::after(world.table, &tasks);
    // Long after it was due, and still no missed run.
    world.pass("14:20:00");
    assert_eq!(world.runs(), [(RunTrigger::Schedule, slot("13"))]);
    assert_eq!(
        (world.noted.len(), world.next()),
        (0, "2026-06-10T15:00:00Z".to_owned())
    );
    assert!(world.table.waiting().is_empty());
}

#[test]
fn runs_that_may_overlap_start_together_after_a_drain() {
    let mut world = World::new(&[with(TaskConcurrency::Allow, MissedRuns::Skip)]);
    world.is_draining = true;
    world.pass_with("12:00:00", &["t", "t"]);
    world.is_draining = false;
    world.pass("12:00:05");
    assert_eq!((world.started.len(), world.table.waiting().len()), (2, 0));
}

#[test]
fn a_waiting_run_does_not_start_again_when_the_daemon_ended_before_it_saved_the_times() {
    for (missed, time) in [(MissedRuns::Skip, "13:00:03"), (MissedRuns::RunOnce, "13:30:00")] {
        let tasks = [with(TaskConcurrency::Queue, missed)];
        let mut world = World::new(&tasks);
        world.pass("12:00:00");
        let before = world.table.states.clone();
        world.is_draining = true;
        world.pass(time);
        world.table.states = before;
        world = World::after(world.table, &tasks);
        world.pass(time);
        world.succeed("13:40:00");
        world.pass("13:40:05");
        assert_eq!(
            (world.started.len(), world.next()),
            (1, "2026-06-10T14:00:00Z".to_owned())
        );
    }
}

#[test]
fn the_end_of_a_run_starts_nothing_during_a_drain() {
    let mut world = two_slots(TaskConcurrency::Queue);
    world.is_draining = true;
    world.end("14:10:00", RunStatus::Cancelled, Some(RunReason::Cancelled {}));
    assert_eq!((world.started.len(), world.table.waiting().len()), (1, 1));
}

#[test]
fn a_request_starts_a_task_and_an_unknown_one_is_logged() {
    let mut world = World::new(&[task("t")]);
    world.pass_with("12:00:00", &["t", "ghost"]);
    assert_eq!(world.runs(), [(RunTrigger::Manual, String::new())]);
    assert_eq!(world.warnings, ["ignoring a request to run unknown task 'ghost'"]);
}

#[test]
fn the_user_hears_why_a_task_does_not_start() {
    let mut world = World::new(&[task("t")]);
    let moment = world.moment("12:00:00");
    let steps = world.table.run_now("t", &moment).unwrap();
    assert!(steps.is_some());
    let again = world.table.run_now("t", &moment).unwrap_err();
    assert_eq!(again.to_string(), "task 't' is already running (concurrency: forbid)");
    let unknown = world.table.run_now("nope", &moment).unwrap_err();
    assert_eq!(unknown.to_string(), "no task named 'nope' (tasks: in the config)");
}

#[test]
fn a_config_that_cannot_be_used_leaves_the_tasks_as_they_were() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    world.table.set_tasks(None);
    world.pass("13:00:01");
    assert_eq!(world.started.len(), 1);
}

#[test]
fn waiting_runs_of_a_task_that_is_gone_are_dropped_once_the_config_can_be_used() {
    let mut world = two_slots(TaskConcurrency::Queue);
    let mut table = Timetable::new(BTreeMap::new(), world.table.waiting);
    table.set_tasks(None);
    world.table = table;
    world.pass("14:10:00");
    assert_eq!((world.table.waiting().len(), world.warnings.len()), (1, 0));
    world.table.set_tasks(Some(Vec::new()));
    world.pass("14:10:05");
    assert!(world.table.waiting().is_empty());
    let warning = "dropping the queued runs of 't', which is no longer configured";
    assert_eq!(world.warnings, [warning]);
}

#[test]
fn a_failure_raises_an_alert_until_a_run_succeeds() {
    let mut world = World::new(&[hourly("t")]);
    world.pass("12:00:00");
    assert!(world.alerts().is_empty());
    world.end("12:10:00", RunStatus::Failed, Some(RunReason::Exited { code: 1 }));
    let reason = RunReason::Exited { code: 1 }.describe();
    assert_eq!(world.alerts(), [format!("task:t task t: {reason}")]);
    world.end("12:20:00", RunStatus::TimedOut, None);
    assert_eq!(world.alerts(), ["task:t task t: timedOut"]);
    world.disabled.insert("t".to_owned());
    assert!(world.alerts().is_empty());
    world.disabled.clear();
    world.succeed("12:30:00");
    assert!(world.alerts().is_empty());

    let quiet = Task {
        notify: false,
        ..hourly("t")
    };
    world.table.set_tasks(Some(vec![quiet]));
    world.end("12:40:00", RunStatus::Failed, None);
    assert!(world.alerts().is_empty());
}

#[test]
fn a_schedule_without_a_next_time_never_runs() {
    let never = Task {
        schedule: Some(TaskSchedule::Cron {
            expression: kinhin_config::CronExpression::parse("0 * * * *").unwrap(),
            time_zone: "Nowhere/Land".to_owned(),
            is_zone_written: true,
        }),
        ..task("t")
    };
    let mut world = World::new(&[never]);
    world.pass("12:00:00");
    world.pass("13:00:00");
    assert!(world.started.is_empty());
}
