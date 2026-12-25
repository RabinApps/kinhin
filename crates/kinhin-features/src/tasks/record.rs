//! What is remembered of tasks and their runs, in the files of the Swift engine. `TaskRunRecord.swift`.

use std::time::Duration;

use kinhin_domain::{Iso8601Date, Redactor};
use serde::{Deserialize, Serialize};

use super::{RunReason, describe_seconds};

/// How a run ended, or that it goes on.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum RunStatus {
    /// It goes on.
    Running,
    /// Its command returned 0.
    Succeeded,
    /// It went wrong.
    Failed,
    /// It took too long and was stopped.
    TimedOut,
    /// Someone stopped it.
    Cancelled,
    /// It was due while an earlier one was going.
    Skipped,
    /// It was due while kinhin did not run.
    Missed,
}

impl RunStatus {
    /// Whether an alert tells about it.
    #[must_use]
    pub const fn is_failure(self) -> bool {
        matches!(self, Self::Failed | Self::TimedOut | Self::Missed)
    }

    /// The name in the files and in the output of the command.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Running => "running",
            Self::Succeeded => "succeeded",
            Self::Failed => "failed",
            Self::TimedOut => "timedOut",
            Self::Cancelled => "cancelled",
            Self::Skipped => "skipped",
            Self::Missed => "missed",
        }
    }
}

/// What started a run.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum RunTrigger {
    /// The schedule.
    Schedule,
    /// The user.
    Manual,
    /// One run for all that were missed (`missed: run-once`).
    CatchUp,
    /// A look at whether the task can run here.
    Check,
}

/// One run of a task.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", from = "WrittenRun")]
pub struct RunRecord {
    /// Eight hexadecimal digits.
    pub id: String,
    /// The name of the task.
    pub task: String,
    /// What started it.
    pub trigger: RunTrigger,
    /// When it was due, if the schedule started it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scheduled_for: Option<Iso8601Date>,
    /// When it started.
    pub started_at: Iso8601Date,
    /// When it ended.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ended_at: Option<Iso8601Date>,
    /// How it ended.
    pub status: RunStatus,
    /// How often it was tried, the first time included.
    pub attempts: i64,
    /// What its command returned.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub exit_code: Option<i32>,
    /// Why it did not succeed.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<RunReason>,
    /// What it waits for before its command starts, while it does. The Swift engine passes over it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub waiting_for: Option<String>,
    /// The files it left, by their path in the folder of its artifacts.
    pub artifacts: Vec<String>,
}

/// A run as any version wrote it.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WrittenRun {
    id: String,
    task: String,
    trigger: RunTrigger,
    scheduled_for: Option<Iso8601Date>,
    started_at: Iso8601Date,
    ended_at: Option<Iso8601Date>,
    status: RunStatus,
    attempts: i64,
    exit_code: Option<i32>,
    reason: Option<RunReason>,
    /// The reason, before it was more than a text.
    message: Option<String>,
    waiting_for: Option<String>,
    artifacts: Option<Vec<String>>,
}

impl From<WrittenRun> for RunRecord {
    fn from(run: WrittenRun) -> Self {
        Self {
            id: run.id,
            task: run.task,
            trigger: run.trigger,
            scheduled_for: run.scheduled_for,
            started_at: run.started_at,
            ended_at: run.ended_at,
            status: run.status,
            attempts: run.attempts,
            exit_code: run.exit_code,
            reason: reason(run.reason, run.message),
            waiting_for: run.waiting_for,
            artifacts: run.artifacts.unwrap_or_default(),
        }
    }
}

fn reason(reason: Option<RunReason>, message: Option<String>) -> Option<RunReason> {
    reason.or(message.map(|text| RunReason::Legacy { text }))
}

impl RunRecord {
    /// How long it took, such as `90s`: whole seconds, and at least one. `None` while it goes on.
    #[must_use]
    pub fn took(&self) -> Option<String> {
        let ended = self.ended_at?.timestamp();
        let seconds = ended.seconds_since(self.started_at.timestamp()).round();
        // A clock that was set back meanwhile gives less than nothing.
        let seconds = Duration::try_from_secs_f64(seconds).unwrap_or_default().as_secs();
        Some(describe_seconds(i64::try_from(seconds).unwrap_or(i64::MAX).max(1)))
    }

    /// Masks the reason.
    #[must_use]
    pub fn redacted(mut self, redactor: &dyn Redactor) -> Self {
        self.reason = self.reason.map(|reason| reason.redacted(redactor));
        self
    }
}

/// What is known of a task between two looks at the schedule, and after a restart.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", from = "WrittenState")]
pub struct ScheduleState {
    /// When it runs next.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub next_run: Option<Iso8601Date>,
    /// The schedule that `next_run` is for ([`describe_schedule`](super::describe_schedule)).
    pub fingerprint: String,
    /// The last run that ended.
    #[serde(rename = "lastRunID", skip_serializing_if = "Option::is_none")]
    pub last_run_id: Option<String>,
    /// How it ended.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_status: Option<RunStatus>,
    /// When it ended.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_run_at: Option<Iso8601Date>,
    /// When a run last succeeded.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_success_at: Option<Iso8601Date>,
    /// Why the last run did not succeed.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_reason: Option<RunReason>,
}

/// The same as any version wrote it.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WrittenState {
    next_run: Option<Iso8601Date>,
    fingerprint: Option<String>,
    #[serde(rename = "lastRunID")]
    last_run_id: Option<String>,
    last_status: Option<RunStatus>,
    last_run_at: Option<Iso8601Date>,
    last_success_at: Option<Iso8601Date>,
    last_reason: Option<RunReason>,
    last_message: Option<String>,
}

impl From<WrittenState> for ScheduleState {
    fn from(state: WrittenState) -> Self {
        Self {
            next_run: state.next_run,
            fingerprint: state.fingerprint.unwrap_or_default(),
            last_run_id: state.last_run_id,
            last_status: state.last_status,
            last_run_at: state.last_run_at,
            last_success_at: state.last_success_at,
            last_reason: reason(state.last_reason, state.last_message),
        }
    }
}

/// A run that waits for an earlier one, or for the end of a drain.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PendingRun {
    /// What started it.
    pub trigger: RunTrigger,
    /// When it was due.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scheduled_for: Option<Iso8601Date>,
}

/// A run that `kinhin task run` asks the daemon for.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RunRequest {
    /// Its own name.
    pub id: String,
    /// The task.
    pub task: String,
    /// When it was asked for.
    pub requested_at: Iso8601Date,
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::*;

    struct Mask;

    impl Redactor for Mask {
        fn redact(&self, text: &str) -> String {
            text.replace("hunter22", "it")
        }
    }

    #[test]
    fn a_run_reads_and_writes_as_in_swift() {
        let written = json!({
            "id": "0a1b2c3d", "task": "nightly", "trigger": "catch-up", "scheduledFor": "2026-06-10T03:00:00Z",
            "startedAt": "2026-06-10T03:00:01Z", "endedAt": "2026-06-10T03:01:00Z", "status": "timedOut",
            "attempts": 2, "exitCode": 7, "reason": {"exited": {"code": 7}}, "artifacts": ["report.json"],
        });
        let run: RunRecord = serde_json::from_value(written.clone()).unwrap();
        assert_eq!(run.trigger, RunTrigger::CatchUp);
        assert_eq!(run.reason, Some(RunReason::Exited { code: 7 }));
        assert_eq!(serde_json::to_value(&run).unwrap(), written);
    }

    /// The Swift engine reads such a run too, and passes over what it does not know.
    #[test]
    fn a_run_that_waits_says_for_what() {
        let written = json!({
            "id": "1", "task": "nightly", "trigger": "manual", "startedAt": "2026-06-10T03:00:01Z", "status": "running",
            "attempts": 1, "waitingFor": "a slot", "artifacts": [],
        });
        let run: RunRecord = serde_json::from_value(written.clone()).unwrap();
        assert_eq!(run.waiting_for.as_deref(), Some("a slot"));
        assert_eq!(serde_json::to_value(&run).unwrap(), written);
    }

    #[test]
    fn a_run_took_at_least_a_second_once_it_is_over() {
        for (ended, expected) in [
            (None, None),
            (Some("2026-06-10T03:01:30.6Z"), Some("91s")),
            (Some("2026-06-10T05:00:00Z"), Some("2h")),
            (Some("2026-06-10T03:00:00.1Z"), Some("1s")),
            (Some("2026-06-10T02:00:00Z"), Some("1s")),
        ] {
            let mut run = json!({
                "id": "1", "task": "nightly", "trigger": "manual", "startedAt": "2026-06-10T03:00:00Z",
                "status": "failed", "attempts": 1,
            });
            if let Some(ended) = ended {
                run["endedAt"] = json!(ended);
            }
            let run: RunRecord = serde_json::from_value(run).unwrap();
            assert_eq!(run.took().as_deref(), expected);
        }
    }

    #[test]
    fn a_run_of_an_older_version_has_a_message() {
        let written = json!({
            "id": "1", "task": "nightly", "trigger": "schedule", "startedAt": "2026-06-10T03:00:01Z",
            "status": "failed", "attempts": 1, "message": "no luck with hunter22",
        });
        let run: RunRecord = serde_json::from_value(written).unwrap();
        let run = run.redacted(&Mask);
        assert_eq!(run.reason.as_ref().unwrap().describe(), "no luck with it");
        let again = json!({
            "id": "1", "task": "nightly", "trigger": "schedule", "startedAt": "2026-06-10T03:00:01Z",
            "status": "failed", "attempts": 1, "reason": {"legacy": {"_0": "no luck with it"}}, "artifacts": [],
        });
        assert_eq!(serde_json::to_value(run).unwrap(), again);
    }

    #[test]
    fn what_is_known_of_a_task_reads_and_writes_as_in_swift() {
        let written = json!({
            "nextRun": "2026-06-11T03:00:00Z", "fingerprint": "0 3 * * * (UTC)", "lastRunID": "0a1b2c3d",
            "lastStatus": "succeeded", "lastRunAt": "2026-06-10T03:01:00Z", "lastSuccessAt": "2026-06-10T03:01:00Z",
        });
        let state: ScheduleState = serde_json::from_value(written.clone()).unwrap();
        assert_eq!(serde_json::to_value(state).unwrap(), written);
        let old: ScheduleState = serde_json::from_value(json!({"lastMessage": "why"})).unwrap();
        let why = RunReason::Legacy { text: "why".to_owned() };
        assert_eq!((old.fingerprint.as_str(), old.last_reason), ("", Some(why)));
    }

    #[test]
    fn a_waiting_run_reads_and_writes_as_in_swift() {
        for written in [
            json!({"trigger": "manual"}),
            json!({"trigger": "schedule", "scheduledFor": "2026-06-10T03:00:00Z"}),
        ] {
            let run: PendingRun = serde_json::from_value(written.clone()).unwrap();
            assert_eq!(serde_json::to_value(run).unwrap(), written);
        }
    }

    #[test]
    fn a_status_has_one_name_and_says_whether_it_is_a_failure() {
        for (status, name, is_failure) in [
            (RunStatus::Running, "running", false),
            (RunStatus::Succeeded, "succeeded", false),
            (RunStatus::Failed, "failed", true),
            (RunStatus::TimedOut, "timedOut", true),
            (RunStatus::Cancelled, "cancelled", false),
            (RunStatus::Skipped, "skipped", false),
            (RunStatus::Missed, "missed", true),
        ] {
            assert_eq!(serde_json::to_value(status).unwrap(), Value::from(name));
            assert_eq!((status.as_str(), status.is_failure()), (name, is_failure));
        }
    }
}
