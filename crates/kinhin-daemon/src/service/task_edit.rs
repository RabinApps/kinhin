//! `task_save` and `task_preview`: a task that a client wants in the config file. `TasksConfigEditor.swift`, which can
//! only add one.

use kinhin_config::{ConfigError, Edit, EditError, Task, TaskDraft, token_name};
use kinhin_core::credentials::{self, Account, CredentialError, CredentialStore};
use kinhin_core::host;
use kinhin_core::redact::MASK;
use kinhin_domain::{Redactor, Secret};
use kinhin_features::tasks::placement;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::TaskPreviewReply;

use super::Service;
use super::accounts::saved;
use crate::doctor::TokenState;
use crate::tasks::Tasks;
use crate::workshop::ChangeError;
use crate::{Answer, ConfigChange, Refusal, TaskChange, Workshop};

/// A change of the config file that is good, but not made yet.
struct Planned {
    /// The file it is good for.
    revision: String,
    task: Task,
    edit: Edit,
}

impl Service {
    /// Adds a task to the config file or changes one, and stores its secrets: all of it or nothing. The schedule finds
    /// the new file by itself.
    pub(super) async fn save_task(&self, change: Box<TaskChange>) -> Result<Answer, Refusal> {
        let tasks = self.tasks.clone();
        let save = move |workshop: &Workshop| workshop.save_task(&tasks, &change);
        self.workshop.away(save).await.flatten().map(|()| Answer::empty())
    }

    /// What saving a task would come to. It changes nothing, and a task that cannot be saved is an answer.
    pub(super) async fn preview_task(&self, change: Box<TaskChange>) -> Result<Answer, Refusal> {
        let tasks = self.tasks.clone();
        let look = move |workshop: &Workshop| workshop.preview_task(&tasks, &change);
        self.workshop
            .away(look)
            .await
            .and_then(|preview| Answer::with(&preview))
    }
}

impl Workshop {
    /// Adds a task to the config file, and returns it as it is there. It needs no daemon: one that runs finds the new file
    /// by itself. `TasksConfigEditor.add`
    ///
    /// # Errors
    /// When a `tasks:` entry could not say this, the name is taken, or the file is missing or cannot be written.
    pub async fn add_task(&self, task: TaskDraft) -> Result<Task, Refusal> {
        let change = TaskChange {
            task,
            replaces: None,
            secret_values: Vec::new(),
        };
        let add = move |workshop: &Self| {
            let planned = workshop.planned(&change).map_err(|error| workshop.told(&error))?;
            workshop.write_task(&planned).map(|()| planned.task)
        };
        self.away(add).await.flatten()
    }

    /// Stores `value` for the secrets of tasks that name `item`, and returns where it is, as messages call the place.
    ///
    /// # Errors
    /// When `item` cannot be a name, `value` is empty, or it was not stored.
    pub async fn set_task_secret(&self, item: &str, value: &SecretText) -> Result<&'static str, Refusal> {
        let both = account(item).and_then(|account| given(item, value).map(|value| (account, value)));
        let (account, value) = both?;
        let save = move |workshop: &Self| {
            workshop.with_store(|store| store.set(&account, &value).map(|()| store.saved_place()))
        };
        self.away(save).await.flatten()
    }

    /// Whether `item` has a value.
    ///
    /// # Errors
    /// When nobody can tell.
    pub async fn has_task_secret(&self, item: &str) -> Result<bool, Refusal> {
        let account = account(item)?;
        let look = move |workshop: &Self| workshop.with_store(|store| store.get(&account));
        self.away(look).await.flatten().map(|value| value.is_some())
    }

    /// Removes the value of `item`. One that is not there is no error.
    ///
    /// # Errors
    /// When it may still be there.
    pub async fn delete_task_secret(&self, item: &str) -> Result<(), Refusal> {
        let account = account(item)?;
        let delete = move |workshop: &Self| workshop.with_store(|store| store.delete(&account));
        self.away(delete).await.flatten()
    }

    fn save_task(&self, tasks: &Tasks, change: &TaskChange) -> Result<(), Refusal> {
        let planned = self.planned(change).map_err(|error| self.told(&error))?;
        let secrets = usable(&planned.task, change)?;
        let name = &planned.task.name;
        let renamed = change.replaces.as_ref().filter(|old| *old != name);
        // A task that the user switched off stays off under its new name, also in the moment before this ends.
        let before = renamed
            .map(|old| tasks.switch(name, tasks.is_enabled(old)))
            .transpose()?;
        let edit = || self.write_task(&planned);
        let done = if secrets.is_empty() {
            edit()
        } else {
            let store = credentials::open(self.credentials.clone());
            let done = store.map_err(|error| Refusal::new(error.to_string()));
            let done =
                done.and_then(|store| with_secrets(|account, value| swap(&*store, account, value), &secrets, edit));
            done.map_err(|why| Refusal::new(self.redactor.redact(why.reason())))
        };
        // The entry of the old name would only count for a task that gets that name later.
        let (name, is_enabled) = match (renamed, before) {
            (Some(old), _) if done.is_ok() => (old, true),
            (_, Some(before)) => (name, before),
            (_, None) => return done,
        };
        let switched = tasks.switch(name, is_enabled).map(drop);
        done.and(switched)
    }

    fn write_task(&self, planned: &Planned) -> Result<(), Refusal> {
        let edits = ConfigChange::Edits(vec![planned.edit.clone()]);
        let outcome = self.change_config(&planned.revision, &edits);
        outcome
            .map_err(|error| self.told(&error))
            .and_then(|outcome| saved(&outcome))
    }

    fn preview_task(&self, tasks: &Tasks, change: &TaskChange) -> TaskPreviewReply {
        let mut items: Vec<_> = change
            .task
            .secrets
            .values()
            .map(|secret| secret.keychain.clone())
            .collect();
        items.sort();
        items.dedup();
        let (mut stored_secrets, mut secrets_problem) = (Vec::new(), None);
        for item in items {
            match self.token_state(&Account::task(&item)) {
                TokenState::Stored => stored_secrets.push(item),
                TokenState::Missing => {}
                TokenState::Unreadable(why) => secrets_problem = Some(why),
            }
        }
        let planned = self.planned(change).map_err(|error| self.told(&error));
        let task = planned.as_ref().ok().map(|planned| &planned.task);
        let place = task.and_then(|task| placement(task, host::OS).err());
        TaskPreviewReply {
            next_runs: task
                .map(|task| tasks.next_runs(task))
                .unwrap_or_default()
                .into_iter()
                .map(Into::into)
                .collect(),
            place_problem: place.map(|why| why.to_string()),
            problem: planned.err().map(|why| why.reason().to_owned()),
            secrets_problem,
            stored_secrets,
        }
    }

    /// Works out `change` for the config file as it is now, which has to be there.
    fn planned(&self, change: &TaskChange) -> Result<Planned, ChangeError> {
        let revision = self.config_revision();
        let text = self.config_bytes().and_then(|bytes| self.config_text(bytes))?;
        let old = change.replaces.as_ref().map(|name| {
            let tasks = self.load(&text).map_err(ChangeError::Invalid)?.config.tasks;
            let missing = || EditError::Unsupported(format!("no task named '{name}' in config.yaml"));
            let old = tasks.into_iter().find(|task| task.name == *name);
            old.ok_or_else(missing).map_err(ChangeError::from)
        });
        let old = old.transpose()?;
        let draft = old
            .as_ref()
            .map_or_else(|| change.task.clone(), |old| self.unmasked(&change.task, old));
        let task = self.read_task(&draft).map_err(ChangeError::Invalid)?;
        let edit = Edit::SaveTask {
            old: old.map(Box::new),
            new: Box::new(task.clone()),
        };
        self.changed(&text, &ConfigChange::Edits(vec![edit.clone()]))?;
        Ok(Planned { revision, task, edit })
    }

    /// `draft` with what was hidden from the client, where it sent that back as it was shown. Elsewhere a mask stays one,
    /// and is refused.
    fn unmasked(&self, draft: &TaskDraft, old: &Task) -> TaskDraft {
        let kept = |new: &str, old: &str| {
            let is_as_shown = new.contains(MASK) && self.redactor.redact(old) == new;
            if is_as_shown { old.to_owned() } else { new.to_owned() }
        };
        let env = draft.env.iter().map(|(name, value)| {
            let old = old.env.get(name).map_or("", String::as_str);
            (name.clone(), kept(value, old))
        });
        TaskDraft {
            run: kept(&draft.run, &old.run),
            env: env.collect(),
            ..draft.clone()
        }
    }

    fn read_task(&self, draft: &TaskDraft) -> Result<Task, ConfigError> {
        self.with_facts(|facts| draft.read(facts))
    }

    fn told(&self, error: &ChangeError) -> Refusal {
        Refusal::new(self.without_secrets(&error.to_string(), None))
    }
}

/// The new values of `change` as they are stored. Each has to be for a secret of `task`, so that a client cannot change
/// another one by mistake.
fn usable(task: &Task, change: &TaskChange) -> Result<Vec<(Account, Secret<String>)>, Refusal> {
    let values = change.secret_values.iter().map(|(item, value)| {
        if !task.secrets.values().any(|secret| secret.keychain == *item) {
            return Err(Refusal::new(format!(
                "the task has no secret '{item}', so its value was not stored"
            )));
        }
        given(item, value).map(|value| (Account::task(item), value))
    });
    values.collect()
}

/// Where the value of `item` is stored.
fn account(item: &str) -> Result<Account, Refusal> {
    let name = token_name(item).ok_or_else(|| {
        let text =
            format!("'{item}' cannot be the name of a secret: use letters, digits, '.', '_' or '-', at most 128");
        Refusal::new(text)
    });
    name.map(|name| Account::task(&name))
}

/// `value` as it is stored for `item`. White space around it comes from a copy or a file.
fn given(item: &str, value: &SecretText) -> Result<Secret<String>, Refusal> {
    let value = value.expose().trim();
    if value.is_empty() {
        return Err(Refusal::new(format!("no value given for the secret '{item}'")));
    }
    Ok(Secret::new(value.to_owned()))
}

/// Puts `value` in the place of what `store` has for `account`, or nothing, and returns what it had.
fn swap(
    store: &dyn CredentialStore,
    account: &Account,
    value: Option<&Secret<String>>,
) -> Result<Option<Secret<String>>, CredentialError> {
    store.get(account).and_then(|old| {
        let done = value.map_or_else(|| store.delete(account), |value| store.set(account, value));
        done.map(|()| old)
    })
}

/// Stores `secrets` with `swap` and does `save`. When one of them fails, the store has again what it had.
fn with_secrets(
    swap: impl Fn(&Account, Option<&Secret<String>>) -> Result<Option<Secret<String>>, CredentialError>,
    secrets: &[(Account, Secret<String>)],
    save: impl FnOnce() -> Result<(), Refusal>,
) -> Result<(), Refusal> {
    let mut before = Vec::new();
    let stored = secrets.iter().try_for_each(|(account, value)| {
        let old = swap(account, Some(value));
        old.map(|old| before.push((account, old)))
    });
    let failed = |error: CredentialError| Refusal::new(format!("nothing was saved: {error}"));
    let Err(why) = stored.map_err(failed).and_then(|()| save()) else {
        return Ok(());
    };
    let undone = before.iter().rev().map(|(account, old)| swap(account, old.as_ref()));
    // Every one is tried, whatever happens to the others.
    match undone.filter_map(Result::err).last() {
        Some(error) => Err(Refusal::new(format!(
            "{} — and a secret still has its new value: {error}",
            why.reason()
        ))),
        None => Err(why),
    }
}

#[cfg(test)]
mod tests;
