//! A benchmark that the daemon does: it has the fleet, and pauses it.

use std::time::Duration;

use kinhin_daemon::{Client, fleet_load};
use kinhin_features::bench::{BenchError, progress_line};
use kinhin_schema::rpc::{BenchmarkOptions, BenchmarkReport, BenchmarkRunStatus, BenchmarkRunStatusState as State};
use tokio::time::sleep;

use super::{Screen, failure};
use crate::commands::control::refused;
use crate::failure::{Failure, NEEDS_ATTENTION, USAGE};
use crate::process::{EndRequest, Input};

/// How long to wait before the daemon is asked again.
const POLL: Duration = Duration::from_secs(2);

/// Whether the fleet may be paused.
pub(super) struct Agreement {
    pub(super) is_given: bool,
    /// Where a person can answer, if one is there.
    pub(super) input: Option<Input>,
}

/// Starts it and follows it to its end. When `ended` comes first, the daemon ends it too: nobody would look after it.
pub(super) async fn run(
    daemon: &Client,
    options: BenchmarkOptions,
    agreement: Agreement,
    mut ended: EndRequest,
    screen: &mut Screen<'_>,
) -> Result<BenchmarkReport, Failure> {
    tokio::select! {
        biased;
        () = &mut ended => return Err(failure(BenchError::Cancelled)),
        agreed = agree(daemon, agreement, screen) => agreed?,
    }
    let options = BenchmarkOptions {
        confirmed: true,
        ..options
    };
    // Not cut short: without the id nobody could cancel it.
    let id = daemon.bench_start(&options).await.map_err(refused)?;
    screen.line(&format!("started {id} in the daemon (Ctrl-C cancels it)"));
    tokio::select! {
        biased;
        () = ended => {
            // It may have ended by now.
            daemon.bench_cancel(Some(id.clone())).await.map_err(refused)?;
            Err(failure(BenchError::Cancelled))
        }
        report = follow(daemon, &id, screen) => report,
    }
}

/// Asks whether the fleet may be paused, if it has instances.
async fn agree(daemon: &Client, agreement: Agreement, screen: &mut Screen<'_>) -> Result<(), Failure> {
    if agreement.is_given {
        return Ok(());
    }
    let load = fleet_load(&daemon.status(false).await.map_err(refused)?);
    if load.active == 0 {
        return Ok(());
    }
    let fleet = format!("the fleet has {} live VM(s) ({} busy)", load.active, load.busy);
    let Some(input) = agreement.input else {
        let text =
            format!("{fleet} and a benchmark pauses it; pass --yes to allow that when not running in a terminal");
        return Err(Failure::new(text, USAGE));
    };
    screen
        .output
        .ask(&format!("{fleet}. Pause it while the benchmark runs? [y/N] "));
    let answer = input.line().await.unwrap_or_default().to_lowercase();
    if ["y", "yes"].contains(&answer.as_str()) {
        return Ok(());
    }
    Err(Failure::new("cancelled: the fleet was left running", NEEDS_ATTENTION))
}

async fn follow(daemon: &Client, id: &str, screen: &mut Screen<'_>) -> Result<BenchmarkReport, Failure> {
    let mut last = String::new();
    loop {
        sleep(POLL).await;
        let run = daemon.bench_status(Some(id.to_owned())).await.map_err(refused)?;
        let line = progress_line(&run.progress);
        if line != last && !line.is_empty() {
            screen.line(&line);
            last = line;
        }
        if run.state != State::Running {
            return report_of(run);
        }
    }
}

/// The report of a run that has ended.
fn report_of(run: BenchmarkRunStatus) -> Result<BenchmarkReport, Failure> {
    let failed = |step: &str, detail: String| {
        failure(BenchError::StepFailed {
            step: step.to_owned(),
            detail,
        })
    };
    match run.state {
        State::Finished => {
            let missing = || failed("report", "the daemon returned no report".to_owned());
            run.report.ok_or_else(missing)
        }
        State::Cancelled => Err(failure(BenchError::Cancelled)),
        // Also a state that only a newer daemon knows.
        _ => Err(failed(
            "benchmark",
            run.error.unwrap_or_else(|| "unknown error".to_owned()),
        )),
    }
}
