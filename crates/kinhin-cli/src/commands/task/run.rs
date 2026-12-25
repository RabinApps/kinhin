//! `task run`.

use std::pin::pin;

use kinhin_config::Task;
use kinhin_core::host;
use kinhin_core::log::LogWriter;
use kinhin_daemon::Workshop;
use kinhin_features::tasks::{PendingRun, RunEvent, RunRecord, RunStatus, RunTrigger, StoreError, placement};
use serde::Serialize;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::named;
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::{EndRequest, Machine};

/// What `--json` prints when a daemon takes the run.
#[derive(Serialize)]
struct QueuedDocument<'a> {
    queued: &'a str,
    task: &'a str,
}

/// Asks the daemon for a run, or runs the task here when there is none.
pub(super) async fn run(machine: Machine, name: &str, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    let is_alive = machine.client().is_alive().await;
    // Before anything is started, so that a request to end is never missed.
    let ended = machine.listen_in_terminal()?;
    let (workshop, writer) = machine.workshop()?;
    let task = named(&workshop, name)?;
    // At once, and with the reason. A daemon would only write it into the history.
    placement(&task, host::OS).map_err(|why| Failure::new(why.to_string(), RUNTIME))?;
    if is_alive {
        let request = workshop.task_store().request_run(name, workshop.clock.wall().into());
        let request = request.map_err(not_written)?;
        if is_json {
            output.print_json(&QueuedDocument {
                queued: &request.id,
                task: name,
            });
        } else {
            output.print(&format!(
                "queued a run of '{name}'; follow it with `kinhin task logs {name}`"
            ));
        }
        return Ok(0);
    }
    let running = run_here(&workshop, &task, ended, |text| {
        if !is_json {
            output.print_task_text(text);
        }
    });
    let record = with_log(&workshop, writer, running).await;
    output.end_task_text();
    if is_json {
        output.print_json(&record);
    } else {
        let why = record.reason.as_ref().map(|reason| format!(" — {}", reason.describe()));
        let (id, status) = (&record.id, record.status.as_str());
        output.print(&format!("run {id}: {status}{}", why.unwrap_or_default()));
    }
    Ok(match record.status {
        RunStatus::Succeeded => 0,
        RunStatus::Cancelled => CANCELLED,
        _ => NEEDS_ATTENTION,
    })
}

/// Runs `task` and gives `show` what it prints. When the process is asked to end, what the task runs in is ended and the
/// run is recorded first.
async fn run_here(workshop: &Workshop, task: &Task, ended: EndRequest, mut show: impl FnMut(&str) + Send) -> RunRecord {
    let asked = PendingRun {
        trigger: RunTrigger::Manual,
        scheduled_for: None,
    };
    let (runner, cancel) = (workshop.task_runner(), CancellationToken::new());
    let mut on_event = |event: RunEvent<'_>| {
        if let RunEvent::Text(text) = event {
            show(text);
        }
    };
    until_ended(runner.run(task, asked, &cancel, &mut on_event), ended, &cancel).await
}

/// Does `work`, and cancels it when the process is asked to end. It then still ends what the task runs in.
pub(super) async fn until_ended<T>(work: impl Future<Output = T>, ended: EndRequest, cancel: &CancellationToken) -> T {
    let mut work = pin!(work);
    tokio::select! {
        biased;
        done = &mut work => done,
        () = ended => {
            cancel.cancel();
            work.await
        }
    }
}

/// Does `work`, and returns once what it logged is written.
pub(super) async fn with_log<T>(workshop: &Workshop, writer: LogWriter, work: impl Future<Output = T>) -> T {
    let writing = spawn_blocking(|| writer.run());
    let done = work.await;
    workshop.log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    done
}

#[allow(clippy::needless_pass_by_value, reason = "for `map_err`")]
pub(super) fn not_written(error: StoreError) -> Failure {
    Failure::new(error.to_string(), NEEDS_ATTENTION)
}
