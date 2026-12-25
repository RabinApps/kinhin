//! `task add`.

use std::collections::BTreeMap;

use kinhin_config::{ScheduleDraft, Task, TaskDraft, TaskRuntime, TaskSchedule, TaskSecret};
use kinhin_core::host;
use kinhin_features::tasks::{describe_schedule, placement};
use serde::Serialize;

use crate::arguments::AddTask;
use crate::failure::{CONFIG, Failure, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, asked: AddTask, output: &mut Output) -> Result<u8, Failure> {
    let is_json = asked.json;
    let draft = draft(asked)?;
    let (workshop, _) = machine.workshop()?;
    let added = workshop.add_task(draft).await;
    let task = added.map_err(|why| Failure::new(why.into_reason(), CONFIG))?;
    if is_json {
        output.print_json(&TaskDocument::new(&task));
    } else {
        for line in told(&task) {
            output.print(&line);
        }
    }
    // It is in the config all the same: someone may add it here for another machine, or install what is missing later.
    if let Err(why) = placement(&task, host::OS) {
        output.warn(&format!("it cannot run here: {why}"));
    }
    Ok(0)
}

fn draft(asked: AddTask) -> Result<TaskDraft, Failure> {
    // Written down, so that the task keeps its times when this machine moves to another time zone.
    let usual_zone = asked.cron.is_some().then(kinhin_config::Machine::time_zone);
    let schedule = ScheduleDraft {
        cron: asked.cron,
        time_zone: asked.timezone.or(usual_zone),
        every: asked.every,
    };
    Ok(TaskDraft {
        name: asked.name,
        run: asked.run,
        schedule: (schedule != ScheduleDraft::default()).then_some(schedule),
        runtime: asked.runtime,
        image: asked.image,
        isolation: asked.isolation,
        profile: asked.profile,
        timeout: asked.timeout,
        retries: asked.retries,
        concurrency: asked.concurrency,
        missed: asked.missed,
        env: asked.env.into_iter().collect(),
        secrets: secrets(asked.secret, asked.env_secret)?,
        network: asked.network,
        artifacts: asked.artifact,
        allow_read: Vec::new(),
        inspect_tls: asked.inspect_tls,
        notify: asked.no_notify.then_some(false),
    })
}

/// The secrets that are files only, and those that are variables too. `TaskCommand.secretEntries`
fn secrets(
    files: Vec<(String, String)>,
    variables: Vec<(String, String)>,
) -> Result<BTreeMap<String, TaskSecret>, Failure> {
    let entry = |in_environment| {
        move |(name, keychain): (String, String)| {
            let secret = TaskSecret {
                keychain,
                in_environment,
            };
            (name, secret)
        }
    };
    let mut secrets: BTreeMap<_, _> = files.into_iter().map(entry(false)).collect();
    for (name, secret) in variables.into_iter().map(entry(true)) {
        let before = secrets.insert(name.clone(), secret);
        if before.is_some_and(|before| !before.in_environment) {
            let text = format!("'{name}' is given to both --secret and --env-secret; use one");
            return Err(Failure::new(text, USAGE));
        }
    }
    Ok(secrets)
}

fn told(task: &Task) -> Vec<String> {
    let name = &task.name;
    let how = task
        .schedule
        .as_ref()
        .map_or_else(|| format!("run it with `kinhin task run {name}`"), describe_schedule);
    let mut lines = vec![format!("added task '{name}' ({how})")];
    if !task.secrets.is_empty() {
        lines.push("store each secret with `kinhin task set-secret ITEM` before the first run".to_owned());
    }
    lines
}

/// A task as `--json` shows it. `TaskDefinition`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct TaskDocument<'a> {
    name: &'a str,
    run: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    schedule: Option<ScheduleDocument<'a>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    runtime: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    image: Option<&'a str>,
    isolation: &'a str,
    profile: &'a str,
    timeout: i64,
    retries: i64,
    concurrency: &'a str,
    missed: &'a str,
    env: &'a BTreeMap<String, String>,
    secrets: BTreeMap<&'a str, SecretDocument<'a>>,
    network: &'a [String],
    allow_read: &'a [String],
    #[serde(rename = "inspectTLS")]
    inspect_tls: bool,
    artifacts: &'a [String],
    notify: bool,
}

#[derive(Serialize)]
#[serde(untagged)]
enum ScheduleDocument<'a> {
    Cron { cron: &'a str, timezone: &'a str },
    Every { every: i64 },
}

#[derive(Serialize)]
#[serde(untagged)]
enum SecretDocument<'a> {
    File(&'a str),
    Variable { keychain: &'a str, env: bool },
}

impl<'a> TaskDocument<'a> {
    fn new(task: &'a Task) -> Self {
        let schedule = task.schedule.as_ref().map(|schedule| match schedule {
            TaskSchedule::Cron {
                expression, time_zone, ..
            } => ScheduleDocument::Cron {
                cron: expression.source(),
                timezone: time_zone,
            },
            TaskSchedule::Every(every) => ScheduleDocument::Every { every: *every },
        });
        let secret = |secret: &'a TaskSecret| {
            let keychain = &secret.keychain;
            if secret.in_environment {
                SecretDocument::Variable { keychain, env: true }
            } else {
                SecretDocument::File(keychain)
            }
        };
        let secrets = task.secrets.iter().map(|(name, it)| (name.as_str(), secret(it)));
        Self {
            name: &task.name,
            run: &task.run,
            schedule,
            runtime: task.runtime.map(TaskRuntime::as_str),
            image: task.image.as_deref(),
            isolation: task.isolation.as_str(),
            profile: task.profile.as_str(),
            timeout: task.timeout,
            retries: task.retries,
            concurrency: task.concurrency.as_str(),
            missed: task.missed.as_str(),
            env: &task.env,
            secrets: secrets.collect(),
            network: &task.network,
            allow_read: &task.allow_read,
            inspect_tls: task.inspect_tls,
            artifacts: &task.artifacts,
            notify: task.notify,
        }
    }
}
