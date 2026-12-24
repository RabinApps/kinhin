//! A task as a form or a command line has it, checked by the rules of `tasks:`. `TaskDraft.swift`.

use std::collections::BTreeMap;

use crate::error::Result;
use crate::facts::Facts;
use crate::tasks::{Task, TaskSecret, read_one};
use crate::written;

/// What someone typed for a task. Nothing in it is checked yet.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TaskDraft {
    /// Its name.
    pub name: String,
    /// The command, or the path of a script.
    pub run: String,
    /// When it runs by itself, if it does.
    pub schedule: Option<ScheduleDraft>,
    /// Where it runs, or `None` for what fits its isolation.
    pub runtime: Option<String>,
    /// What its container runs, or `None` for the usual image.
    pub image: Option<String>,
    /// How far it is kept from this machine, or `None` for the strictest.
    pub isolation: Option<String>,
    /// What the sandbox allows, or `None` for the least.
    pub profile: Option<String>,
    /// How many seconds a run may take, or `None` for the usual time.
    pub timeout: Option<i64>,
    /// More tries after one that failed.
    pub retries: Option<i64>,
    /// What happens when it is due while it still runs.
    pub concurrency: Option<String>,
    /// What happens to the runs that were due while kinhin was off.
    pub missed: Option<String>,
    /// Its environment variables.
    pub env: BTreeMap<String, String>,
    /// What it gets from the secret store, by the name it knows it by.
    pub secrets: BTreeMap<String, TaskSecret>,
    /// The hosts it may reach.
    pub network: Vec<String>,
    /// What is kept of its folder.
    pub artifacts: Vec<String>,
    /// What else a run in the sandbox may read.
    pub allow_read: Vec<String>,
    /// Whether the sandbox looks into its https connections.
    pub inspect_tls: bool,
    /// Whether an alert says when a run fails or is missed.
    pub notify: Option<bool>,
}

/// When a task runs by itself, as typed.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ScheduleDraft {
    /// A cron expression.
    pub cron: Option<String>,
    /// The IANA name of its time zone, or `None` for that of this machine.
    pub time_zone: Option<String>,
    /// Every so many seconds.
    pub every: Option<i64>,
}

impl TaskDraft {
    /// The task that this describes.
    ///
    /// # Errors
    /// [`ConfigError`](crate::ConfigError) with the first thing that a `tasks:` entry could not say.
    pub fn read(&self, facts: &Facts) -> Result<Task> {
        let schedule = self.schedule.clone().map(|schedule| written::TaskSchedule {
            cron: schedule.cron,
            timezone: schedule.time_zone,
            every: schedule.every.map(duration),
        });
        let secret = |(name, secret): (&String, &TaskSecret)| {
            let secret = written::Secret {
                keychain: secret.keychain.clone(),
                env: secret.in_environment,
            };
            (name.clone(), secret)
        };
        let entry = written::Task {
            name: Some(self.name.clone()),
            run: Some(self.run.clone()),
            schedule,
            runtime: self.runtime.clone(),
            image: self.image.clone(),
            isolation: self.isolation.clone(),
            profile: self.profile.clone(),
            timeout: self.timeout.map(duration),
            retries: self.retries,
            concurrency: self.concurrency.clone(),
            missed: self.missed.clone(),
            env: Some(self.env.clone()),
            secrets: Some(self.secrets.iter().map(secret).collect()),
            network: Some(self.network.clone()),
            artifacts: Some(self.artifacts.clone()),
            allow_read: Some(self.allow_read.clone()),
            inspect_tls: Some(self.inspect_tls),
            notify: self.notify,
        };
        read_one(&entry, "task", facts)
    }
}

/// The seconds in `90s`, `30m`, `6h`, `1d`, `2w` or `90`, as `timeout:` and `every:` have them. `None` for no such time
/// and for none at all. `TaskDuration.parse`
#[must_use]
pub fn duration_seconds(text: &str) -> Option<i64> {
    written::Duration(text.to_owned()).seconds()
}

fn duration(seconds: i64) -> written::Duration {
    written::Duration(duration_text(seconds))
}

/// The shortest text that means exactly `seconds`: 21600 is `6h`, 5400 is `90m`, 90 is `90s`. `TaskDuration.format`.
pub(crate) fn duration_text(seconds: i64) -> String {
    let units = [("w", 604_800), ("d", 86_400), ("h", 3600), ("m", 60)];
    let unit = units.iter().find(|(_, size)| seconds >= *size && seconds % size == 0);
    let (unit, size) = unit.copied().unwrap_or(("s", 1));
    format!("{}{unit}", seconds / size)
}
