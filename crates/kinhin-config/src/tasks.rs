//! `tasks:`: commands that run on a schedule.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::HostOs;

use crate::alerts::keychain_name;
use crate::cron::CronExpression;
use crate::error::{ConfigError, Result};
use crate::facts::Facts;
use crate::text::{is_tame, is_word, trim_spaces};
use crate::value::{Choice, choose_listed};
use crate::{read_rules, task_hosts, written};

choice! {
    /// How far a run is kept from this host.
    pub enum TaskIsolation {
        /// Each run has a new instance.
        Strict = "strict",
        /// The runs of a task share an instance or a sandbox.
        Shared = "shared",
        /// It runs on the host.
        None = "none",
    }
}

choice! {
    /// What a run in the sandbox is allowed.
    pub enum SandboxProfile {
        /// What scripts need: no network, and no writing outside its folder.
        Generic = "generic",
        /// The npm registry too.
        Node = "node",
        /// What building with Xcode needs.
        Xcode = "xcode",
    }
}

choice! {
    /// What happens when a run is due while the last one still runs.
    pub enum TaskConcurrency {
        /// It is left out.
        Forbid = "forbid",
        /// It starts after the last one.
        Queue = "queue",
        /// It starts too.
        Allow = "allow",
    }
}

choice! {
    /// What happens to runs that were due while kinhin was off.
    pub enum MissedRuns {
        /// They are left out.
        Skip = "skip",
        /// One run makes up for all of them.
        RunOnce = "run-once",
    }
}

choice! {
    /// Where a task runs.
    pub enum TaskRuntime {
        /// In a Tart VM.
        Tart = "tart",
        /// In an Apple container.
        Container = "container",
        /// In a Docker container.
        Docker = "docker",
        /// On the host, in a sandbox.
        Sandboxed = "sandboxed",
    }
}

/// One `tasks` entry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Task {
    /// `name`: its own name among the tasks.
    pub name: String,
    /// `run`: a command, or the path of a script.
    pub run: String,
    /// `schedule`, or `None` when it only runs on request.
    pub schedule: Option<TaskSchedule>,
    /// `runtime`, or `None` for the one that fits its isolation.
    pub runtime: Option<TaskRuntime>,
    /// `image`: what its VM or container runs, or `None` for the runtime's own.
    pub image: Option<String>,
    /// `isolation`.
    pub isolation: TaskIsolation,
    /// `profile`: for a run in the sandbox.
    pub profile: SandboxProfile,
    /// `timeout`: seconds a run may take.
    pub timeout: i64,
    /// `retries`: more tries after one that failed.
    pub retries: i64,
    /// `concurrency`.
    pub concurrency: TaskConcurrency,
    /// `missed`.
    pub missed: MissedRuns,
    /// `env`: its environment variables.
    pub env: BTreeMap<String, String>,
    /// `secrets`: what it gets from the secret store, by the name it knows it by.
    pub secrets: BTreeMap<String, TaskSecret>,
    /// `network`: the hosts it may reach.
    pub network: Vec<String>,
    /// `artifacts`: what is kept of its folder, as paths in there.
    pub artifacts: Vec<String>,
    /// `allow_read`: more that a run in the sandbox may read. Absolute, or in `~`.
    pub allow_read: Vec<String>,
    /// `inspect_tls`: the sandbox looks into its https connections.
    pub inspect_tls: bool,
    /// `notify`: an alert says when a run fails or is missed.
    pub notify: bool,
}

/// `tasks[].schedule`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TaskSchedule {
    /// At fixed times.
    Cron {
        /// The times.
        expression: CronExpression,
        /// The IANA name of the time zone they are in.
        time_zone: String,
    },
    /// Every so many seconds.
    Every(i64),
}

/// One `tasks[].secrets` entry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TaskSecret {
    /// The name it is stored under.
    pub keychain: String,
    /// `env`: it is an environment variable too, not only a file.
    pub in_environment: bool,
}

impl Task {
    /// Whether it runs on the host in a sandbox.
    #[must_use]
    pub const fn is_sandboxed(&self) -> bool {
        matches!(
            (self.isolation, self.runtime),
            (TaskIsolation::Shared, None)
                | (
                    TaskIsolation::Shared | TaskIsolation::Strict,
                    Some(TaskRuntime::Sandboxed)
                )
        )
    }
}

pub(crate) fn read(written: &[written::Task], facts: &Facts) -> Result<Vec<Task>> {
    let mut names = BTreeSet::new();
    let entries = written.iter().enumerate().map(|(index, entry)| {
        let key = format!("tasks[{index}]");
        let task = read_one(entry, &key, facts)?;
        if !names.insert(task.name.clone()) {
            invalid!("{key}.name '{}' is used twice", task.name);
        }
        Ok(task)
    });
    entries.collect()
}

fn read_one(written: &written::Task, key: &str, facts: &Facts) -> Result<Task> {
    let name = name(written.name.as_deref().unwrap_or_default(), key)?;
    let run = written.run.as_deref().map(str::trim).unwrap_or_default();
    if run.is_empty() {
        invalid!("{key}.run is required (the command or script to run)");
    }
    let schedule = written.schedule.as_ref();
    let schedule = schedule
        .map(|schedule| read_schedule(schedule, key, facts))
        .transpose()?;
    let isolation = one_of(written.isolation.as_deref(), key, "isolation")?.unwrap_or(TaskIsolation::Strict);
    let profile = one_of(written.profile.as_deref(), key, "profile")?.unwrap_or(SandboxProfile::Generic);
    let concurrency = one_of(written.concurrency.as_deref(), key, "concurrency")?;
    let missed = one_of(written.missed.as_deref(), key, "missed")?;
    let runtime = one_of(written.runtime.as_deref(), key, "runtime")?;
    let image = written.image.as_deref().map(trim_spaces);
    if image == Some("") {
        invalid!("{key}.image must not be empty");
    }
    let timeout = written
        .timeout
        .as_ref()
        .map(|timeout| read_timeout(timeout, key))
        .transpose()?;
    let retries = written.retries.unwrap_or(0);
    if !(0..=10).contains(&retries) {
        invalid!("{key}.retries must be between 0 and 10, got {retries}");
    }
    let env = written.env.clone().unwrap_or_default();
    check_environment(&env, key)?;
    let secrets = read_secrets(written.secrets.iter().flatten(), key)?;
    if let Some(both) = env.keys().find(|name| secrets.contains_key(*name)) {
        invalid!("{key}: {both} is set in both env and secrets");
    }
    let network = each(written.network.as_deref(), |raw| {
        task_hosts::read(raw, &format!("{key}.network"))
    })?;
    let artifacts = each(written.artifacts.as_deref(), |raw| {
        artifact(raw, &format!("{key}.artifacts"))
    })?;
    let allow_read = each(written.allow_read.as_deref(), |raw| {
        read_path(raw, &format!("{key}.allow_read"), facts)
    })?;
    let task = Task {
        name,
        run: run.to_owned(),
        schedule,
        runtime,
        image: image.map(str::to_owned),
        isolation,
        profile,
        timeout: timeout.unwrap_or(3600),
        retries,
        concurrency: concurrency.unwrap_or(TaskConcurrency::Forbid),
        missed: missed.unwrap_or(MissedRuns::Skip),
        env,
        secrets,
        network,
        artifacts,
        allow_read,
        inspect_tls: written.inspect_tls.unwrap_or(false),
        notify: written.notify.unwrap_or(true),
    };
    check_combination(&task, key, facts.host.os)?;
    Ok(task)
}

fn name(raw: &str, key: &str) -> Result<String> {
    let name = trim_spaces(raw);
    if name.chars().count() > 64 || !is_tame(name) || name.starts_with('.') {
        invalid!(
            "{key}.name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), got \
             '{raw}'"
        );
    }
    Ok(name.to_owned())
}

fn one_of<T: Choice>(raw: Option<&str>, key: &str, name: &str) -> Result<Option<T>> {
    raw.map(|raw| choose_listed(raw, &format!("{key}.{name}"))).transpose()
}

/// Every item of a list, read with `read`.
fn each(raw: Option<&[String]>, read: impl Fn(&str) -> Result<String>) -> Result<Vec<String>> {
    raw.unwrap_or_default().iter().map(|item| read(item)).collect()
}

fn read_schedule(written: &written::TaskSchedule, key: &str, facts: &Facts) -> Result<TaskSchedule> {
    let key = format!("{key}.schedule");
    match (&written.cron, &written.every) {
        (None, None) => invalid!("{key} needs cron (with an optional timezone) or every"),
        (Some(_), Some(_)) => invalid!("{key} has both cron and every; use one"),
        (None, Some(every)) => {
            if written.timezone.is_some() {
                invalid!("{key}.timezone applies to cron, not every");
            }
            let seconds = duration(every, &format!("{key}.every"))?;
            if seconds < 60 {
                invalid!("{key}.every must be at least 1m, got '{}'", every.0);
            }
            Ok(TaskSchedule::Every(seconds))
        }
        (Some(cron), None) => {
            let time_zone = written.timezone.as_deref();
            if let Some(name) = time_zone.filter(|name| !facts.probe.is_time_zone(name)) {
                invalid!("{key}.timezone '{name}' is not an IANA time zone (Europe/London)");
            }
            let expression = CronExpression::parse(cron).map_err(|source| ConfigError::Cron {
                key: format!("{key}.cron"),
                source,
            })?;
            Ok(TaskSchedule::Cron {
                expression,
                time_zone: time_zone.unwrap_or(facts.time_zone).to_owned(),
            })
        }
    }
}

fn read_timeout(written: &written::Duration, key: &str) -> Result<i64> {
    let seconds = duration(written, &format!("{key}.timeout"))?;
    if seconds > 7 * 86_400 {
        invalid!("{key}.timeout must be between 1s and 7d, got '{}'", written.0);
    }
    Ok(seconds)
}

/// The seconds in `90s`, `30m`, `6h`, `1d`, `2w` or `90`: more than none.
fn duration(written: &written::Duration, key: &str) -> Result<i64> {
    let raw = &written.0;
    let text = trim_spaces(raw).to_lowercase();
    let units = [("s", 1), ("m", 60), ("h", 3600), ("d", 86_400), ("w", 604_800)];
    let with_unit = units
        .iter()
        .find_map(|(unit, seconds)| Some((text.strip_suffix(unit)?, *seconds)));
    let (digits, unit) = with_unit.unwrap_or((&text, 1));
    let is_number = |c: char| c.is_ascii_digit();
    if !is_word(digits, is_number, is_number) || digits.bytes().all(|digit| digit == b'0') {
        invalid!("{key}: invalid duration '{raw}': use a number and a unit, such as 90s, 30m, 6h or 1d");
    }
    // Only a number that is too large does not parse now. It stays the longest time there is.
    Ok(digits.parse::<i64>().unwrap_or(i64::MAX).saturating_mul(unit))
}

fn check_environment(env: &BTreeMap<String, String>, key: &str) -> Result<()> {
    for (name, value) in env {
        check_variable(name, &format!("{key}.env"))?;
        if value.contains('\0') {
            invalid!("{key}.env.{name} must not contain NUL");
        }
    }
    Ok(())
}

fn check_variable(name: &str, key: &str) -> Result<()> {
    let is_first = |c: char| c.is_alphabetic() || c == '_';
    if !is_word(name, is_first, |c| is_first(c) || c.is_numeric()) {
        invalid!("{key} has '{name}': environment variable names use letters, digits and '_'");
    }
    Ok(())
}

fn read_secrets<'a>(
    written: impl Iterator<Item = (&'a String, &'a written::Secret)>,
    key: &str,
) -> Result<BTreeMap<String, TaskSecret>> {
    let key = format!("{key}.secrets");
    let secrets = written.map(|(name, secret)| {
        check_variable(name, &key)?;
        let secret = TaskSecret {
            keychain: keychain_name(&secret.keychain, &format!("{key}.{name}"))?,
            in_environment: secret.env,
        };
        Ok((name.clone(), secret))
    });
    secrets.collect()
}

/// A path or pattern in the task's own folder.
fn artifact(raw: &str, key: &str) -> Result<String> {
    let path = trim_spaces(raw);
    if path.is_empty() || path.starts_with(['/', '~']) || path.split('/').any(|part| part == "..") {
        invalid!("{key} has '{raw}': use a path relative to the working directory, without '..'");
    }
    Ok(path.to_owned())
}

/// A path the sandbox may open. It has no wildcards, which the sandbox would fill in.
fn read_path(raw: &str, key: &str, facts: &Facts) -> Result<String> {
    if facts.host.os == HostOs::Windows {
        invalid!("{key}: a {} has no sandbox for tasks", facts.host.os.noun());
    }
    let path = trim_spaces(raw);
    let expanded = facts.expand(path);
    let has_dots = path.split('/').any(|part| matches!(part, "." | ".."));
    if !expanded.starts_with('/') || has_dots || path.contains(['*', '?', '[', ']']) {
        invalid!("{key} has '{raw}': use an absolute path or ~/…, without '..' or wildcards");
    }
    if let Some(reason) = read_rules::refusal(&expanded, facts) {
        invalid!("{key} has '{raw}': {reason}");
    }
    Ok(path.to_owned())
}

/// Refuses keys that contradict each other. A task must never run with less protection than it says.
fn check_combination(task: &Task, key: &str, os: HostOs) -> Result<()> {
    if task.isolation == TaskIsolation::None {
        if task.profile != SandboxProfile::Generic {
            invalid!("{key}: profile applies to the sandbox; remove it with isolation none");
        }
        if task.runtime.is_some() || task.image.is_some() {
            invalid!(
                "{key}: isolation none runs on this {}; remove runtime and image",
                os.noun()
            );
        }
        if !task.network.is_empty() {
            invalid!("{key}: network cannot be enforced with isolation none; remove it");
        }
    }
    let mut in_environment = task.secrets.iter().filter(|(_, secret)| secret.in_environment);
    if task.isolation != TaskIsolation::Strict
        && let Some((name, _)) = in_environment.next()
    {
        invalid!(
            "{key}.secrets.{name}: env: true needs isolation strict, because under isolation {} another job of your \
             user can read the environment",
            task.isolation.as_str()
        );
    }
    if !task.is_sandboxed() && !task.allow_read.is_empty() {
        invalid!("{key}: allow_read applies to the sandbox; remove it");
    }
    if !task.is_sandboxed() && task.inspect_tls {
        invalid!("{key}: inspect_tls applies to the sandbox; remove it");
    }
    if task.inspect_tls && task.network.is_empty() && task.profile != SandboxProfile::Node {
        invalid!("{key}: inspect_tls needs network hosts to inspect; add network or remove it");
    }
    if task.image.is_some() && matches!(task.runtime, None | Some(TaskRuntime::Sandboxed)) {
        invalid!("{key}.image needs runtime tart, container or docker");
    }
    Ok(())
}
