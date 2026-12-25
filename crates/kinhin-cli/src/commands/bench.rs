//! `bench`. `BenchCommand.swift`.

mod options;
mod served;

use kinhin_daemon::{DaemonLock, Error, Workshop, lock_path};
use kinhin_features::bench::{BenchError, Progress, has_failures, summary, validate};
use kinhin_schema::rpc::{BenchmarkOptions, BenchmarkReport};
use tokio::sync::mpsc::unbounded_channel;
use tokio_util::sync::CancellationToken;

use super::foreground::{until_ended, with_log};
use crate::arguments::Benchmark;
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

/// Measures, in the daemon when one runs, and shows the report.
pub(super) async fn run(mut machine: Machine, asked: Benchmark, output: &mut Output) -> Result<u8, Failure> {
    let options = options::read(&asked, &machine.working_directory)?;
    // Before anything is started, so that a request to end is never missed.
    let ended = machine.listen_in_terminal()?;
    let (input, is_interactive) = (machine.input(), machine.is_interactive);
    let daemon = machine.client();
    let (workshop, writer) = machine.workshop()?;
    validate(&options, &*workshop.os, &workshop.home)?;
    let mut screen = Screen {
        output,
        is_quiet: asked.json,
    };
    let report = if daemon.is_alive().await {
        let agreement = served::Agreement {
            is_given: asked.fleet.yes,
            input: is_interactive.then_some(input),
        };
        served::run(&daemon, options, agreement, ended, &mut screen).await?
    } else {
        let cancel = CancellationToken::new();
        let measuring = Box::pin(here(&workshop, &options, &cancel, &mut screen));
        with_log(&workshop, writer, until_ended(measuring, ended, &cancel)).await?
    };
    if asked.json {
        output.print_json(&report);
    } else {
        let file = workshop.bench_reports().path(&report);
        output.print(&format!("{}\n\nreport: {}", summary(&report), file.display()));
    }
    Ok(if has_failures(&report) { NEEDS_ATTENTION } else { 0 })
}

/// Shows how far it is, for a person.
struct Screen<'a> {
    output: &'a mut Output,
    is_quiet: bool,
}

impl Screen<'_> {
    fn line(&mut self, line: &str) {
        if !self.is_quiet {
            self.output.note(&format!("… {line}"));
        }
    }
}

fn failure(error: BenchError) -> Failure {
    match error {
        BenchError::Cancelled => Failure::new("cancelled", CANCELLED),
        error => error.into(),
    }
}

/// Measures in this process. No daemon can start meanwhile.
async fn here(
    workshop: &Workshop,
    options: &BenchmarkOptions,
    cancel: &CancellationToken,
    screen: &mut Screen<'_>,
) -> Result<BenchmarkReport, Failure> {
    let _alone = DaemonLock::acquire(&*workshop.os, &lock_path(&workshop.paths)).map_err(|error| match error {
        // A fleet in a terminal has it too, and answers nobody.
        Error::AlreadyRunning => Failure::new(
            "a fleet runs in another terminal, or something else of kinhin works here; stop that first",
            RUNTIME,
        ),
        error => error.into(),
    })?;
    let bench = workshop.bench(workshop.config()?, None)?;
    let (told, mut lines) = unbounded_channel::<String>();
    let progress = Progress::told(move |line| {
        told.send(line.to_owned()).ok();
    });
    // It owns the progress, so the lines end with it.
    let measuring = async move { bench.run_once(options, &progress, cancel).await };
    let showing = async {
        while let Some(line) = lines.recv().await {
            screen.line(&line);
        }
    };
    let (report, ()) = tokio::join!(measuring, showing);
    report.map_err(failure)
}
