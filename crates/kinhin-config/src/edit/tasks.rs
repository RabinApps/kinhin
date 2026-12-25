//! Writing an entry of `tasks:`. `TasksConfigEditor.swift`, which can only add one.

use std::rc::Rc;

use super::EditError;
use super::surgery::{Document, Step};
use super::value::Value;
use crate::task_draft::duration_text;
use crate::tasks::{MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskSchedule};
use crate::yaml::Node;

/// Adds `new`, or puts it in the place of `old`. Of that one only the keys that say something else now are written, so
/// the comments of the others stay, and a default that someone wrote down does too.
pub(super) fn save(document: &mut Document, old: Option<&Task>, new: &Task) -> Result<(), EditError> {
    let find = |document: &Document, name: &str| {
        let tasks = document.get(&["tasks"])?;
        let is_named = |entry: &Rc<Node>| {
            let entries = entry.entries().unwrap_or_default();
            // The loader ignores white space around a name.
            let written = Node::find(&entries, "name").and_then(Node::text);
            written.is_some_and(|written| written.trim() == name)
        };
        tasks.items().iter().position(is_named)
    };
    if old.is_none_or(|old| old.name != new.name) && find(document, &new.name).is_some() {
        let text = format!("a task named '{}' already exists", new.name);
        return Err(EditError::Validation(text));
    }
    let Some(old) = old else {
        let entry = keys(new)
            .into_iter()
            .filter_map(|(key, value)| Some((key.to_owned(), value?)));
        return document.push(&[Step::Key("tasks")], &Value::Map(entry.collect()));
    };
    let Some(index) = find(document, &old.name) else {
        let text = format!("no task named '{}' in config.yaml", old.name);
        return Err(EditError::Unsupported(text));
    };
    let mut both = keys(old).into_iter().zip(keys(new));
    both.try_for_each(|((key, before), (_, now))| {
        let place = [Step::Key("tasks"), Step::Item(index), Step::Key(key)];
        match now {
            now if now == before => Ok(()),
            Some(now) => document.set(&place, &now),
            None => document.remove(&place),
        }
    })
}

/// All keys of an entry in the order in which they are written, without a value where it is the default.
fn keys(task: &Task) -> [(&'static str, Option<Value>); 18] {
    let text = |text: &str| Some(Value::Text(text.to_owned()));
    let word = |word: &str| Value::Word(word.to_owned());
    let flag = |is_written: bool, flag: bool| is_written.then(|| Value::Plain(flag.to_string()));
    let list = |texts: &[String]| (!texts.is_empty()).then(|| Value::texts(texts));
    let map = |entries: Vec<(String, Value)>| (!entries.is_empty()).then_some(Value::Map(entries));
    let env = task
        .env
        .iter()
        .map(|(name, value)| (name.clone(), Value::Text(value.clone())));
    let secrets = task.secrets.iter().map(|(name, secret)| {
        let item = Value::Text(secret.keychain.clone());
        let entry = if secret.in_environment {
            let is_variable = ("env".to_owned(), Value::Plain("true".to_owned()));
            Value::Map(vec![("keychain".to_owned(), item), is_variable])
        } else {
            item
        };
        (name.clone(), entry)
    });
    [
        ("name", text(&task.name)),
        ("run", text(&task.run)),
        ("schedule", task.schedule.as_ref().map(schedule)),
        ("runtime", task.runtime.map(|runtime| word(runtime.as_str()))),
        ("image", task.image.as_deref().and_then(text)),
        (
            "isolation",
            (task.isolation != TaskIsolation::Strict).then(|| word(task.isolation.as_str())),
        ),
        (
            "profile",
            (task.profile != SandboxProfile::Generic).then(|| word(task.profile.as_str())),
        ),
        (
            "timeout",
            (task.timeout != Task::USUAL_TIMEOUT).then(|| Value::Plain(duration_text(task.timeout))),
        ),
        (
            "retries",
            (task.retries != 0).then(|| Value::Plain(task.retries.to_string())),
        ),
        (
            "concurrency",
            (task.concurrency != TaskConcurrency::Forbid).then(|| word(task.concurrency.as_str())),
        ),
        (
            "missed",
            (task.missed != MissedRuns::Skip).then(|| word(task.missed.as_str())),
        ),
        ("env", map(env.collect())),
        ("secrets", map(secrets.collect())),
        ("network", list(&task.network)),
        ("inspect_tls", flag(task.inspect_tls, true)),
        ("allow_read", list(&task.allow_read)),
        ("artifacts", list(&task.artifacts)),
        ("notify", flag(!task.notify, false)),
    ]
}

fn schedule(schedule: &TaskSchedule) -> Value {
    let entries = match schedule {
        TaskSchedule::Cron {
            expression,
            time_zone,
            is_zone_written,
        } => {
            let zone = ("timezone".to_owned(), Value::Text(time_zone.clone()));
            let cron = ("cron".to_owned(), Value::Text(expression.source().to_owned()));
            [cron].into_iter().chain(is_zone_written.then_some(zone)).collect()
        }
        TaskSchedule::Every(seconds) => vec![("every".to_owned(), Value::Plain(duration_text(*seconds)))],
    };
    Value::Map(entries)
}
