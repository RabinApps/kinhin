//! `task check`. `TaskCommand+Analyze.swift`.

use std::path::Path;

use kinhin_core::host;
use kinhin_features::tasks::{CheckReport, RunEvent, RunStatus, placement};
use tokio_util::sync::CancellationToken;

use super::super::foreground::{until_ended, with_log};
use super::analyze::{proposal, warn};
use super::named;
use super::show::table;
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

/// Runs the task here, also beside a daemon: that has nothing to do with it.
pub(super) async fn run(
    machine: Machine,
    asked: &str,
    timeout: i64,
    is_json: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    // Before anything is started, so that a request to end is never missed.
    let ended = machine.listen_in_terminal()?;
    let (workshop, writer) = machine.workshop()?;
    let task = if Path::new(asked).exists() {
        let proposal = proposal(&workshop, asked)?;
        output.note(&format!(
            "analyzed {}: {}",
            proposal.source,
            proposal.languages.join(", ")
        ));
        warn(&proposal, output);
        proposal.task
    } else {
        named(&workshop, asked)?
    };
    placement(&task, host::OS).map_err(|why| Failure::new(why.to_string(), RUNTIME))?;
    let (runner, cancel) = (workshop.task_runner(), CancellationToken::new());
    let mut on_event = |_: RunEvent<'_>| {};
    let checking = runner.check(&task, timeout, &cancel, &mut on_event);
    let report = with_log(&workshop, writer, until_ended(checking, ended, &cancel)).await;
    if is_json {
        output.print_json(&report);
    } else {
        show(&report, output);
    }
    Ok(match report.run_status {
        _ if report.is_passed() => 0,
        RunStatus::Cancelled => CANCELLED,
        _ => NEEDS_ATTENTION,
    })
}

fn show(report: &CheckReport, output: &mut Output) {
    output.print(&format!("check: {}", report.task));
    let rows = report.tools.iter().map(|tool| {
        let version = tool.version.clone().unwrap_or_else(|| "-".to_owned());
        [tool.command.clone(), tool.state.as_str().to_owned(), version]
    });
    output.print(&table(["TOOL", "STATE", "VERSION"], rows));
    let why = report
        .run_reason
        .as_ref()
        .map(|reason| format!(" — {}", reason.describe()));
    let (id, status) = (&report.run_id, report.run_status.as_str());
    output.print(&format!("run {id}: {status}{}", why.unwrap_or_default()));
    if !report.is_passed() && !report.log_tail.is_empty() {
        output.note("last lines of the run:");
        output.note(&report.log_tail);
    }
    output.print(&report.summary());
}
