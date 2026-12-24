//! `task list`, `history`, `logs`, `enable` and `disable`, from the files that the daemon keeps.

use kinhin_config::Task;
use kinhin_core::host;
use kinhin_domain::{Iso8601Date, Redactor};
use kinhin_features::tasks::{RunRecord, RunStatus, describe_schedule, local_time, placement};
use serde::Serialize;

use super::named;
use super::run::not_written;
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

/// One task of `list --json`. `TaskOverview`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Overview {
    name: String,
    run: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    schedule: Option<String>,
    isolation: &'static str,
    runs_in: String,
    enabled: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    next_run: Option<Iso8601Date>,
    #[serde(skip_serializing_if = "Option::is_none")]
    last_status: Option<RunStatus>,
    #[serde(skip_serializing_if = "Option::is_none")]
    last_run_at: Option<Iso8601Date>,
    #[serde(rename = "lastRunID", skip_serializing_if = "Option::is_none")]
    last_run_id: Option<String>,
}

pub(super) fn list(machine: Machine, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let store = workshop.task_store();
    let (states, disabled) = (store.states(), store.disabled());
    let overview = |task: Task| {
        let is_enabled = !disabled.contains(&task.name);
        // The state only has the runs of the daemon. The history has those of `task run` without one too.
        let last = store.run(&task.name, None);
        let next = states.get(&task.name).and_then(|state| state.next_run);
        let place = placement(&task, host::OS).map(|place| place.describe(host::OS));
        Overview {
            // As in the text of the config that the daemon shows: a credential in a command stays there.
            run: workshop.redactor.redact(&task.run),
            schedule: task.schedule.as_ref().map(describe_schedule),
            isolation: task.isolation.as_str(),
            runs_in: place.unwrap_or_else(|_| "cannot run".to_owned()),
            enabled: is_enabled,
            next_run: next.filter(|_| is_enabled && task.schedule.is_some()),
            last_status: last.as_ref().map(|run| run.status),
            last_run_at: last.as_ref().map(|run| run.ended_at.unwrap_or(run.started_at)),
            last_run_id: last.map(|run| run.id),
            name: task.name,
        }
    };
    let rows: Vec<_> = workshop.config()?.tasks.into_iter().map(overview).collect();
    if is_json {
        output.print_json(&rows);
        return Ok(0);
    }
    if rows.is_empty() {
        output.print("no tasks (add one with `kinhin task add NAME --run COMMAND --cron \"0 3 * * *\"`)");
        return Ok(0);
    }
    let rows = rows.into_iter().map(|row| {
        let last = row.last_status.zip(row.last_run_at);
        [
            row.name + if row.enabled { "" } else { " (disabled)" },
            row.schedule.unwrap_or_else(|| "ad hoc".to_owned()),
            row.isolation.to_owned(),
            row.runs_in,
            row.next_run.map_or_else(nothing, shown),
            last.map_or_else(nothing, |(status, at)| format!("{} {}", status.as_str(), shown(at))),
        ]
    });
    let header = ["TASK", "SCHEDULE", "ISOLATION", "RUNS IN", "NEXT", "LAST"];
    output.print(&table(header, rows));
    Ok(0)
}

pub(super) fn history(
    machine: Machine,
    name: Option<&str>,
    limit: usize,
    is_json: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let tasks = match name {
        Some(name) => vec![named(&workshop, name)?],
        None => workshop.config()?.tasks,
    };
    let store = workshop.task_store();
    // Without a daemon nobody else does it, and a run that was killed would go on for ever.
    if let Err(error) = store.interrupt_abandoned_runs(workshop.clock.wall().into()) {
        output.warn(&format!("could not mark interrupted runs: {error}"));
    }
    let mut runs: Vec<_> = tasks.iter().flat_map(|task| store.history(&task.name)).collect();
    runs.sort_by_key(|run| std::cmp::Reverse(run.started_at.timestamp()));
    runs.truncate(limit);
    if is_json {
        output.print_json(&runs);
        return Ok(0);
    }
    if runs.is_empty() {
        output.print("no runs yet");
        return Ok(0);
    }
    let rows = runs.into_iter().map(|run| {
        [
            run.took().unwrap_or_else(nothing),
            run.reason.map(|reason| reason.describe()).unwrap_or_default(),
            run.id,
            run.task,
            run.status.as_str().to_owned(),
            shown(run.started_at),
        ]
    });
    let rows = rows.map(|[took, note, id, task, status, started]| [id, task, status, started, took, note]);
    output.print(&table(["RUN", "TASK", "STATUS", "STARTED", "TOOK", "NOTE"], rows));
    Ok(0)
}

/// Which log to show.
pub(super) struct AskedLog {
    pub(super) name: String,
    /// The id of the run, or its start.
    pub(super) run: Option<String>,
    /// Only so many lines.
    pub(super) tail: Option<usize>,
}

/// What `logs --json` prints.
#[derive(Serialize)]
struct LogDocument {
    run: RunRecord,
    log: String,
}

pub(super) fn logs(machine: Machine, asked: &AskedLog, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    let AskedLog { name, run, tail } = asked;
    let (workshop, _) = machine.workshop()?;
    named(&workshop, name)?;
    let store = workshop.task_store();
    let run = store.run(name, run.as_deref()).ok_or_else(|| {
        let text = run.as_ref().map_or_else(
            || format!("task '{name}' has no runs yet"),
            |id| format!("task '{name}' has no run '{id}'"),
        );
        Failure::new(text, NEEDS_ATTENTION)
    })?;
    // One that did not take place, or has not printed yet, has none.
    let log = store.read_log(&run.id).unwrap_or_default();
    if is_json {
        output.print_json(&LogDocument { run, log });
        return Ok(0);
    }
    let (id, status, started) = (&run.id, run.status.as_str(), shown(run.started_at));
    output.note(&format!("run {id} of {name}: {status}, started {started}"));
    let lines: Vec<_> = log.split_inclusive('\n').collect();
    let first = tail.map_or(0, |tail| lines.len().saturating_sub(tail));
    for line in lines.iter().skip(first) {
        output.print_task_text(line);
    }
    output.end_task_text();
    if !log.is_empty() && !log.ends_with('\n') {
        output.print("");
    }
    Ok(0)
}

/// What `enable --json` and `disable --json` print.
#[derive(Serialize)]
struct SwitchedDocument<'a> {
    task: &'a str,
    enabled: bool,
}

pub(super) fn set_enabled(
    machine: Machine,
    name: &str,
    is_enabled: bool,
    is_json: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    named(&workshop, name)?;
    workshop
        .task_store()
        .set_enabled(name, is_enabled)
        .map_err(not_written)?;
    if is_json {
        output.print_json(&SwitchedDocument {
            task: name,
            enabled: is_enabled,
        });
    } else if is_enabled {
        output.print(&format!("task '{name}' enabled"));
    } else {
        output.print(&format!(
            "task '{name}' disabled (it keeps its history; `task run` still works)"
        ));
    }
    Ok(0)
}

fn nothing() -> String {
    "-".to_owned()
}

fn shown(date: Iso8601Date) -> String {
    local_time(date.timestamp())
}

/// Columns with two spaces between them. The last one is not filled up. `TaskCommand.table`
pub(super) fn table<const N: usize>(header: [&str; N], rows: impl Iterator<Item = [String; N]>) -> String {
    let all: Vec<_> = [header.map(str::to_owned)].into_iter().chain(rows).collect();
    let mut widths = [0; N];
    for row in &all {
        for (width, cell) in widths.iter_mut().zip(row) {
            *width = cell.chars().count().max(*width);
        }
    }
    let lines = all.iter().map(|row| {
        let cells: Vec<_> = row
            .iter()
            .zip(widths)
            .map(|(cell, width)| format!("{cell:width$}"))
            .collect();
        cells.join("  ").trim_end().to_owned()
    });
    lines.collect::<Vec<_>>().join("\n")
}
