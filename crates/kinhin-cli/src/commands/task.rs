//! `task`. `TaskCommand.swift`. None of it needs a daemon: the config, the history and the secrets are files, and a daemon
//! sees what changes in them.

mod add;
mod analyze;
mod check;
mod run;
mod show;

use std::collections::{BTreeMap, BTreeSet};

use kinhin_config::{Config, Task};
use kinhin_daemon::{Refusal, Workshop};
use kinhin_schema::SecretText;

use super::secret::{Prompt, cancelled};
use crate::arguments::{SecretsCommand, TaskCommand};
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, command: TaskCommand, output: &mut Output) -> Result<u8, Failure> {
    let command = match command {
        TaskCommand::Add(task) => return add::run(machine, *task, output).await,
        TaskCommand::Analyze { path, json } => return analyze::run(machine, &path, json, output),
        TaskCommand::Check { task, timeout, json } => {
            return check::run(machine, &task, timeout, json, output).await;
        }
        TaskCommand::List { json } => return show::list(machine, json, output),
        TaskCommand::Run { name, json } => return run::run(machine, &name, json, output).await,
        TaskCommand::Logs { name, run, tail, json } => {
            let asked = show::AskedLog { name, run, tail };
            return show::logs(machine, &asked, json, output);
        }
        TaskCommand::History { name, limit, json } => {
            return show::history(machine, name.as_deref(), limit, json, output);
        }
        TaskCommand::Enable { name, json } => return show::set_enabled(machine, &name, true, json, output),
        TaskCommand::Disable { name, json } => return show::set_enabled(machine, &name, false, json, output),
        TaskCommand::SetSecret { item, token_stdin } => return set(machine, &item, token_stdin, output).await,
        TaskCommand::Secrets { command } => command,
    };
    match command {
        SecretsCommand::List => {
            let (workshop, _) = machine.workshop()?;
            for line in listed(&workshop.config()?) {
                output.print(&line);
            }
            Ok(0)
        }
        SecretsCommand::Check { item } => {
            let (workshop, _) = machine.workshop()?;
            let is_stored = workshop.has_task_secret(&item).await.map_err(failed)?;
            let state = if is_stored { "stored" } else { "missing" };
            output.print(&format!("secret '{item}': {state}"));
            Ok(if is_stored { 0 } else { NEEDS_ATTENTION })
        }
        SecretsCommand::Rotate { item, token_stdin } => set(machine, &item, token_stdin, output).await,
        SecretsCommand::Delete { item } => {
            let (workshop, _) = machine.workshop()?;
            workshop.delete_task_secret(&item).await.map_err(failed)?;
            output.print(&format!("secret '{item}' deleted"));
            Ok(0)
        }
    }
}

async fn set(mut machine: Machine, item: &str, is_piped: bool, output: &mut Output) -> Result<u8, Failure> {
    let mut prompt = Prompt::new(&mut machine)?;
    let question = format!("Value for '{item}' (input hidden), then press Enter:");
    let value = if is_piped {
        prompt.piped().await
    } else {
        prompt.typed(&question, output).await?
    };
    let value = value.map(|value| value.trim().to_owned());
    let (workshop, _) = machine.workshop()?;
    // It only refuses what is empty.
    let confirmed = prompt.confirmed(value, &workshop, output).await;
    let Some(value) = confirmed.map_err(|_| Failure::new("no value entered", NEEDS_ATTENTION))? else {
        return Ok(cancelled(output));
    };
    let place = workshop
        .set_task_secret(item, &SecretText::new(value))
        .await
        .map_err(failed)?;
    output.print(&format!(
        "secret '{item}' stored in {place}; reference it from a task's secrets:"
    ));
    Ok(0)
}

/// The task `name` of the config.
fn named(workshop: &Workshop, name: &str) -> Result<Task, Failure> {
    let task = workshop.config()?.tasks.into_iter().find(|task| task.name == name);
    task.ok_or_else(|| {
        let text = format!("no task named '{name}' (tasks: in the config)");
        Failure::new(text, NEEDS_ATTENTION)
    })
}

fn failed(why: Refusal) -> Failure {
    Failure::new(why.into_reason(), NEEDS_ATTENTION)
}

/// Every item with the tasks that use it.
fn listed(config: &Config) -> Vec<String> {
    let mut items: BTreeMap<&str, BTreeSet<&str>> = BTreeMap::new();
    for task in &config.tasks {
        for secret in task.secrets.values() {
            items.entry(&secret.keychain).or_default().insert(&task.name);
        }
    }
    if items.is_empty() {
        return vec!["no secrets referenced by any task".to_owned()];
    }
    let lines = items.into_iter().map(|(item, tasks)| {
        let tasks: Vec<_> = tasks.into_iter().collect();
        format!("{item}\t{}", tasks.join(", "))
    });
    ["item\ttasks".to_owned()].into_iter().chain(lines).collect()
}
