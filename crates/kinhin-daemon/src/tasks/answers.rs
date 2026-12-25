//! What the `task_*` methods answer. `TaskOverview` and `kinhin task`, for clients that have no access to the files.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_config::{Machine, Task, TaskSchedule};
use kinhin_core::host;
use kinhin_domain::{Redactor, Timestamp};
use kinhin_features::tasks::{
    Placement, RunReason, RunRecord, RunStatus, RunTrigger, ScheduleState, SkipReason, TaskStore, placement,
};
use kinhin_schema::rpc::{
    ConfiguredTask, ConfiguredTaskSchedule, ConfiguredTaskSecret, TaskDetailReply, TaskListReply, TaskListReplyTask,
    TaskListReplyTaskPlace, TaskLogReply, TaskRunRecord, TaskRunRecordArtifact, TaskRunRecordReason,
    TaskRunRecordReasonKind, TaskRunRecordStatus, TaskRunRecordTrigger,
};
use tokio::task::spawn_blocking;

use super::Tasks;
use super::config::Good;
use crate::fleet_status::number;
use crate::{Answer, Refusal};

/// How many lines of a log are sent. `kinhin task logs` shows more.
const LINES: usize = 500;
/// How many seconds back the counts of `task_list` go.
const RECENT: f64 = 24.0 * 60.0 * 60.0;

impl Tasks {
    pub(crate) async fn list(&self) -> Result<Answer, Refusal> {
        self.look(|tasks| {
            let now: Timestamp = tasks.clock.wall().into();
            let Good { config, revision } = tasks.known()?;
            let known = &config.tasks;
            let histories: Vec<_> = known.iter().map(|task| tasks.store.history(&task.name)).collect();
            let recent = histories.iter().flatten();
            let recent: Vec<_> = recent
                .filter(|run| now.seconds_since(run.started_at.timestamp()) < RECENT)
                .collect();
            let count = |is_so: &dyn Fn(&RunRecord) -> bool| number(recent.iter().filter(|run| is_so(run)).count());
            let is_about_missed =
                |run: &&&RunRecord| run.status == RunStatus::Missed || run.trigger == RunTrigger::CatchUp;
            let missed_run = recent
                .iter()
                .filter(is_about_missed)
                .max_by_key(|run| run.started_at.timestamp());
            let shown = Shown::new(tasks);
            let reply = TaskListReply {
                failed: count(&|run| matches!(run.status, RunStatus::Failed | RunStatus::TimedOut)),
                local_time_zone: Machine::time_zone(),
                missed: count(&|run| run.status == RunStatus::Missed),
                missed_run: missed_run.map(|run| shown.run(run)),
                revision: Some(revision),
                succeeded: count(&|run| run.status == RunStatus::Succeeded),
                tasks: known
                    .iter()
                    .zip(&histories)
                    .map(|(task, runs)| shown.summary(task, runs))
                    .collect(),
                time_zones: tasks.time_zones.get_or_init(Machine::time_zones).clone(),
            };
            Answer::with(&reply)
        })
        .await
    }

    pub(crate) async fn detail(&self, name: String) -> Result<Answer, Refusal> {
        self.look(move |tasks| {
            let known = tasks.known()?;
            let task = named(&known, &name)?;
            let runs = tasks.store.history(&name);
            let (mut stored, mut problem) = (Vec::new(), None);
            for secret in task.secrets.values() {
                match tasks.secrets.read(&secret.keychain) {
                    Ok(Some(_)) => stored.push(secret.keychain.clone()),
                    Ok(None) => {}
                    Err(why) => problem = Some(why),
                }
            }
            stored.sort();
            stored.dedup();
            let shown = Shown::new(tasks);
            Answer::with(&TaskDetailReply {
                revision: Some(known.revision.clone()),
                runs: runs.iter().map(|run| shown.run(run)).collect(),
                secrets_problem: problem,
                stored_secrets: stored,
                summary: shown.summary(task, &runs),
            })
        })
        .await
    }

    pub(crate) async fn log(&self, id: String) -> Result<Answer, Refusal> {
        self.look(move |tasks| {
            // Only of a run that is recorded: the id is part of a path.
            let known = tasks.known()?;
            let mut runs = known
                .config
                .tasks
                .iter()
                .filter_map(|task| tasks.store.run(&task.name, Some(&id)));
            let run = runs.next().filter(|_| !id.is_empty()).ok_or_else(|| no_run(&id))?;
            // One that did not take place, or has not printed yet, has none.
            let text = tasks.store.read_log(&run.id).unwrap_or_default();
            let lines: Vec<_> = text.lines().collect();
            let older = lines.len().saturating_sub(LINES);
            Answer::with(&TaskLogReply {
                lines: lines.into_iter().skip(older).map(str::to_owned).collect(),
                truncated: older > 0,
            })
        })
        .await
    }

    /// Runs the task `name` now. One that can run nowhere here is refused, so that whoever asks hears why at once. When the
    /// schedule starts such a task, nobody waits for an answer, and a failed run says it.
    pub(crate) async fn run(&self, name: &str) -> Result<(), Refusal> {
        let asked = name.to_owned();
        let look = self.look(move |tasks| {
            let placed = placement(named(&tasks.known()?, &asked)?, host::OS);
            let placed = placed.map(|_| Answer::empty());
            placed.map_err(|why| Refusal::new(why.to_string()))
        });
        look.await?;
        self.scheduler
            .run_now(name)
            .await
            .map_err(|why| Refusal::new(why.to_string()))
    }

    pub(crate) fn cancel(&self, id: &str) -> Result<(), Refusal> {
        self.scheduler.cancel(id).then_some(()).ok_or_else(|| {
            let text = format!("no run '{id}' is going in the daemon");
            Refusal::new(text)
        })
    }

    pub(crate) async fn set_enabled(&self, name: String, is_enabled: bool) -> Result<(), Refusal> {
        let set = self.look(move |tasks| {
            named(&tasks.known()?, &name)?;
            let written = tasks.store.set_enabled(&name, is_enabled);
            written
                .map(|()| Answer::empty())
                .map_err(|error| Refusal::new(error.to_string()))
        });
        set.await.map(drop)
    }

    /// Reads files, off the async threads.
    async fn look(
        &self,
        read: impl FnOnce(&Self) -> Result<Answer, Refusal> + Send + 'static,
    ) -> Result<Answer, Refusal> {
        let tasks = self.clone();
        let reading = spawn_blocking(move || read(&tasks));
        reading.await.map_err(Refusal::from).and_then(|answer| answer)
    }

    /// The last good config: its tasks are the ones that run.
    pub(crate) fn known(&self) -> Result<Good, Refusal> {
        let current = self.config.current();
        let good = current.or_else(|why| self.config.last_good().ok_or(why));
        good.map_err(Refusal::new)
    }
}

pub(crate) fn named<'a>(known: &'a Good, name: &str) -> Result<&'a Task, Refusal> {
    let task = known.config.tasks.iter().find(|task| task.name == name);
    task.ok_or_else(|| Refusal::new(format!("no task named '{name}' (tasks: in the config)")))
}

fn no_run(id: &str) -> Refusal {
    Refusal::new(format!("no run matches '{id}'"))
}

/// What it takes to show tasks.
struct Shown<'a> {
    store: &'a TaskStore,
    redactor: &'a dyn Redactor,
    states: BTreeMap<String, ScheduleState>,
    disabled: BTreeSet<String>,
}

impl<'a> Shown<'a> {
    fn new(tasks: &'a Tasks) -> Self {
        Self {
            store: &tasks.store,
            redactor: &*tasks.redactor,
            states: tasks.store.states(),
            disabled: tasks.store.disabled(),
        }
    }

    /// `runs` are those of the task, the newest first.
    fn summary(&self, task: &Task, runs: &[RunRecord]) -> TaskListReplyTask {
        let placed = placement(task, host::OS);
        let is_enabled = !self.disabled.contains(&task.name);
        let next = self.states.get(&task.name).and_then(|state| state.next_run);
        TaskListReplyTask {
            enabled: is_enabled,
            last_run: runs.first().map(|run| self.run(run)),
            next_run: next.filter(|_| is_enabled && task.schedule.is_some()),
            place: place(placed.as_ref().ok()),
            place_problem: placed.err().map(|why| why.to_string()),
            running: number(runs.iter().filter(|run| run.status == RunStatus::Running).count()),
            task: self.task(task),
            waiting: Some(number(runs.iter().filter(|run| waits_for(run).is_some()).count())),
        }
    }

    fn run(&self, run: &RunRecord) -> TaskRunRecord {
        let artifact = |path: &String| TaskRunRecordArtifact {
            bytes: self
                .store
                .artifact_size(run, path)
                .and_then(|size| i64::try_from(size).ok()),
            path: path.clone(),
        };
        TaskRunRecord {
            artifacts: run.artifacts.iter().map(artifact).collect(),
            attempts: run.attempts,
            ended_at: run.ended_at,
            exit_code: run.exit_code.map(i64::from),
            id: run.id.clone(),
            reason: run.reason.as_ref().map(reason),
            started_at: run.started_at,
            status: status(run.status),
            task: run.task.clone(),
            trigger: trigger(run.trigger),
            waiting_for: waits_for(run).cloned(),
        }
    }

    fn task(&self, task: &Task) -> ConfiguredTask {
        on_the_wire(task, self.redactor)
    }
}

/// Why `run` does not work yet. A run whose process died while it waited keeps the text, but is over.
fn waits_for(run: &RunRecord) -> Option<&String> {
    let waits_for = run.waiting_for.as_ref();
    waits_for.filter(|_| run.status == RunStatus::Running)
}

/// `task` for a client.
pub(crate) fn on_the_wire(task: &Task, redactor: &dyn Redactor) -> ConfiguredTask {
    // As in the text of the config: what looks like a credential stays here.
    let run = redactor.redact(&task.run);
    let env = task
        .env
        .iter()
        .map(|(name, value)| (name.clone(), redactor.redact(value)));
    let env = env.collect();
    let schedule = task.schedule.as_ref().map(|schedule| match schedule {
        TaskSchedule::Cron {
            expression,
            time_zone,
            is_zone_written,
        } => ConfiguredTaskSchedule {
            cron: Some(expression.source().to_owned()),
            every_seconds: None,
            time_zone: is_zone_written.then(|| time_zone.clone()),
        },
        TaskSchedule::Every(seconds) => ConfiguredTaskSchedule {
            cron: None,
            every_seconds: Some(*seconds),
            time_zone: None,
        },
    });
    let secrets = task.secrets.iter().map(|(name, secret)| {
        let secret = ConfiguredTaskSecret {
            env: secret.in_environment,
            item: secret.keychain.clone(),
        };
        (name.clone(), secret)
    });
    ConfiguredTask {
        allow_read: task.allow_read.clone(),
        artifacts: task.artifacts.clone(),
        concurrency: task.concurrency.as_str().to_owned(),
        image: task.image.clone(),
        inspect_tls: task.inspect_tls,
        isolation: task.isolation.as_str().to_owned(),
        masked: run != task.run || env != task.env,
        missed: task.missed.as_str().to_owned(),
        name: task.name.clone(),
        network: task.network.clone(),
        notify: task.notify,
        profile: task.profile.as_str().to_owned(),
        retries: task.retries,
        runtime: task.runtime.map(|runtime| runtime.as_str().to_owned()),
        schedule,
        secrets: secrets.collect(),
        timeout_seconds: task.timeout,
        env,
        run,
    }
}

const fn place(placement: Option<&Placement>) -> TaskListReplyTaskPlace {
    match placement {
        Some(Placement::Host) => TaskListReplyTaskPlace::Unisolated,
        Some(Placement::Sandbox) => TaskListReplyTaskPlace::SandboxYou,
        Some(Placement::SandboxUser) => TaskListReplyTaskPlace::SandboxUser,
        Some(Placement::Docker) => TaskListReplyTaskPlace::Docker,
        None => TaskListReplyTaskPlace::Unavailable,
    }
}

pub(super) const fn status(status: RunStatus) -> TaskRunRecordStatus {
    match status {
        RunStatus::Running => TaskRunRecordStatus::Running,
        RunStatus::Succeeded => TaskRunRecordStatus::Succeeded,
        RunStatus::Failed => TaskRunRecordStatus::Failed,
        RunStatus::TimedOut => TaskRunRecordStatus::TimedOut,
        RunStatus::Cancelled => TaskRunRecordStatus::Cancelled,
        RunStatus::Skipped => TaskRunRecordStatus::Skipped,
        RunStatus::Missed => TaskRunRecordStatus::Missed,
    }
}

const fn trigger(trigger: RunTrigger) -> TaskRunRecordTrigger {
    match trigger {
        RunTrigger::Schedule => TaskRunRecordTrigger::Schedule,
        RunTrigger::Manual => TaskRunRecordTrigger::Manual,
        RunTrigger::CatchUp => TaskRunRecordTrigger::CatchUp,
        RunTrigger::Check => TaskRunRecordTrigger::Check,
    }
}

/// `reason` in words, with the parts that a client may want to say in its own.
pub(super) fn reason(reason: &RunReason) -> TaskRunRecordReason {
    let plain = |kind| TaskRunRecordReason {
        code: None,
        count: None,
        kind,
        limit_seconds: None,
        message: reason.describe(),
        since: None,
    };
    match reason {
        RunReason::Exited { code } => TaskRunRecordReason {
            code: Some((*code).into()),
            ..plain(TaskRunRecordReasonKind::Exited)
        },
        RunReason::TimedOut { timeout } => TaskRunRecordReason {
            limit_seconds: Some(timeout.0),
            ..plain(TaskRunRecordReasonKind::TimedOut)
        },
        RunReason::Missed { count, since } => TaskRunRecordReason {
            count: Some(*count),
            since: Some(*since),
            ..plain(TaskRunRecordReasonKind::Missed)
        },
        RunReason::Cancelled {} => plain(TaskRunRecordReasonKind::Cancelled),
        RunReason::Interrupted {} => plain(TaskRunRecordReasonKind::Interrupted),
        RunReason::Skipped {
            why: SkipReason::AlreadyRunning,
        } => plain(TaskRunRecordReasonKind::Overlapped),
        RunReason::Skipped {
            why: SkipReason::QueueFull,
        } => plain(TaskRunRecordReasonKind::QueueFull),
        RunReason::Failed { .. } | RunReason::Legacy { .. } | RunReason::Unknown(_) => {
            plain(TaskRunRecordReasonKind::Failed)
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_features::tasks::Seconds;

    use super::TaskRunRecordReasonKind as Kind;
    use super::*;

    #[test]
    fn a_client_gets_the_parts_of_a_reason() {
        let since = Timestamp::parse_iso8601("2026-06-10T12:00:00Z").unwrap().into();
        let of = |it: RunReason| {
            let told = reason(&it);
            assert_eq!(told.message, it.describe());
            (told.kind, told.code.or(told.limit_seconds).or(told.count), told.since)
        };
        let skipped = |why| RunReason::Skipped { why };
        assert_eq!(of(RunReason::Exited { code: 3 }), (Kind::Exited, Some(3), None));
        let timeout = Seconds(60);
        assert_eq!(of(RunReason::TimedOut { timeout }), (Kind::TimedOut, Some(60), None));
        assert_eq!(
            of(RunReason::Missed { count: 2, since }),
            (Kind::Missed, Some(2), Some(since))
        );
        assert_eq!(of(RunReason::Cancelled {}), (Kind::Cancelled, None, None));
        assert_eq!(of(RunReason::Interrupted {}), (Kind::Interrupted, None, None));
        assert_eq!(of(skipped(SkipReason::AlreadyRunning)), (Kind::Overlapped, None, None));
        assert_eq!(of(skipped(SkipReason::QueueFull)), (Kind::QueueFull, None, None));
        let text = "why".to_owned();
        assert_eq!(of(RunReason::Legacy { text }), (Kind::Failed, None, None));
    }

    #[test]
    fn a_task_on_the_machine_itself_is_not_isolated_without_the_sandbox() {
        let host = place(Some(&Placement::Host));
        assert_eq!(host, TaskListReplyTaskPlace::Unisolated);
        let sandbox = place(Some(&Placement::Sandbox));
        assert_eq!(sandbox, TaskListReplyTaskPlace::SandboxYou);
        let user = place(Some(&Placement::SandboxUser));
        assert_eq!(user, TaskListReplyTaskPlace::SandboxUser);
    }

    #[test]
    fn a_status_and_a_trigger_keep_their_names() {
        for it in [
            RunStatus::Running,
            RunStatus::Succeeded,
            RunStatus::Failed,
            RunStatus::TimedOut,
            RunStatus::Cancelled,
            RunStatus::Skipped,
            RunStatus::Missed,
        ] {
            assert_eq!(status(it).as_str(), it.as_str());
        }
        for it in [
            RunTrigger::Schedule,
            RunTrigger::Manual,
            RunTrigger::CatchUp,
            RunTrigger::Check,
        ] {
            assert_eq!(serde_json::to_value(it).unwrap(), trigger(it).as_str());
        }
    }
}
