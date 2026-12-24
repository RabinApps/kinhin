//! The parameters of `task_save`, `task_preview` and `task_check`.

use kinhin_config::{ScheduleDraft, TaskDraft, TaskSecret};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{ConfiguredTask, TaskCheckRequest, TaskPreviewRequest, TaskSaveRequest, TaskSecretValue};

/// A task that a client wants in the config file, or tried before that.
#[derive(Clone, Debug, PartialEq)]
pub struct TaskChange {
    /// The task as typed.
    pub task: TaskDraft,
    /// The name of the task it takes the place of, or `None` for a new one.
    pub replaces: Option<String>,
    /// New values for its secrets, by the name they are stored under.
    pub secret_values: Vec<(String, SecretText)>,
    /// The revision of the config file that the client saw, if it says so. A file that changed since is not written.
    pub revision: Option<String>,
}

/// The change that `task_save` asks for.
pub(super) fn save(asked: TaskSaveRequest) -> Box<TaskChange> {
    Box::new(TaskChange {
        task: draft(asked.task),
        replaces: asked.replaces,
        secret_values: values(asked.secret_values),
        revision: asked.revision,
    })
}

/// The change that `task_preview` asks about.
pub(super) fn preview(asked: TaskPreviewRequest) -> Box<TaskChange> {
    Box::new(TaskChange {
        task: draft(asked.task),
        replaces: asked.replaces,
        secret_values: Vec::new(),
        revision: None,
    })
}

/// The task that `task_check` tries.
pub(super) fn check(asked: TaskCheckRequest) -> Box<TaskChange> {
    Box::new(TaskChange {
        task: draft(asked.task),
        replaces: asked.replaces,
        secret_values: values(asked.secret_values),
        revision: None,
    })
}

fn values(values: Option<Vec<TaskSecretValue>>) -> Vec<(String, SecretText)> {
    let values = values.unwrap_or_default().into_iter();
    values.map(|value| (value.item, value.secret)).collect()
}

fn draft(task: ConfiguredTask) -> TaskDraft {
    let schedule = task.schedule.map(|schedule| ScheduleDraft {
        cron: schedule.cron,
        time_zone: schedule.time_zone,
        every: schedule.every_seconds,
    });
    let secrets = task.secrets.into_iter().map(|(name, secret)| {
        let secret = TaskSecret {
            keychain: secret.item,
            in_environment: secret.env,
        };
        (name, secret)
    });
    TaskDraft {
        name: task.name,
        run: task.run,
        schedule,
        runtime: task.runtime,
        image: task.image,
        isolation: Some(task.isolation),
        profile: Some(task.profile),
        timeout: Some(task.timeout_seconds),
        retries: Some(task.retries),
        concurrency: Some(task.concurrency),
        missed: Some(task.missed),
        env: task.env,
        secrets: secrets.collect(),
        network: task.network,
        artifacts: task.artifacts,
        allow_read: task.allow_read,
        inspect_tls: task.inspect_tls,
        notify: Some(task.notify),
    }
}
