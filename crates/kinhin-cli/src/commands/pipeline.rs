//! `pipeline`: the jobs and steps that busy instances run, and their output. `PipelineCommand.swift`.

mod follow;
mod show;
mod text;

use kinhin_daemon::Client;
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{FleetStatus, PipelineDetail, PipelineJob, VmPhase, VmRecord};
use serde::Serialize;
use serde_json::Value;
use tokio::time::sleep;

use super::live::{REFRESH, REFRESHING, one_line, until_left, with_dates};
use super::status::timestamp;
use crate::arguments::Pipeline;
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// Why there is nothing to show without a daemon.
pub(super) const NO_DAEMON: &str =
    "no daemon running; pipelines are read from a running daemon (kinhin daemon install)";

/// What one instance runs. Without a job there is no pipeline.
#[derive(Serialize)]
struct Entry {
    #[serde(skip_serializing_if = "Option::is_none")]
    pipeline: Option<PipelineDetail>,
    vm: String,
}

/// Exits with 4 without a daemon, and with 1 when there is no such instance, job or step.
pub(super) async fn run(machine: Machine, asked: &Pipeline, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    if !client.is_alive().await {
        return Err(Failure::new(NO_DAEMON, RUNTIME));
    }
    let shows_output = asked.output.step.is_some() || asked.output.log;
    let wrong = if asked.watch && asked.json {
        Some("--watch and --json cannot be combined")
    } else if asked.output.follow && !shows_output {
        Some("--follow needs --step or --log (use --watch to refresh the pipeline view)")
    } else if shows_output && (asked.watch || asked.output.follow && asked.json) {
        Some("output is followed with --follow, and not as --json or with --watch")
    } else {
        None
    };
    if let Some(wrong) = wrong {
        return Err(Failure::new(wrong, USAGE));
    }
    if shows_output {
        let redactor = machine.redactor()?;
        let work = show::output(&client, asked, &redactor, output);
        return if asked.output.follow {
            until_left(&machine, work).await
        } else {
            work.await
        };
    }
    if asked.json {
        let found = document(&client, asked.vm.as_deref(), asked.job.as_deref()).await?;
        output.print_json(&found);
        return Ok(0);
    }
    if !asked.watch {
        output.print(&view(&machine, &client, asked).await?);
        return Ok(0);
    }
    let work = async {
        loop {
            let view = view(&machine, &client, asked).await?;
            output.clear_screen("\n");
            output.print(&view);
            output.print(REFRESHING);
            sleep(REFRESH).await;
        }
    };
    until_left(&machine, work).await
}

/// The `--json` document: every busy instance, or only `vm`, and what each runs. With `job`, only that one, and only the
/// instances that have it. Swift takes a `--job` with `--json` and then prints every job.
pub(super) async fn document(client: &Client, vm: Option<&str>, job: Option<&str>) -> Result<Value, Failure> {
    let mut found = entries(client, vm).await?;
    if let Some(job) = job {
        let is_only = vm.is_some() || found.len() == 1;
        let mut with_job = Vec::new();
        for mut entry in found {
            if let Some(pipeline) = &mut entry.pipeline {
                match find_job(job, pipeline).cloned() {
                    Some(only) => pipeline.jobs = vec![only],
                    None if is_only => return Err(no_job(job, pipeline)),
                    None => continue,
                }
            }
            with_job.push(entry);
        }
        found = with_job;
    }
    Ok(with_dates(serde_json::to_value(found).unwrap_or_default()))
}

async fn entries(client: &Client, vm: Option<&str>) -> Result<Vec<Entry>, Failure> {
    let status = client.status(true).await?;
    let ids = match vm {
        Some(vm) => vec![known(vm, &status)?],
        None => busy(&status),
    };
    let mut found = Vec::new();
    for vm in ids {
        let pipeline = client.pipeline_detail(&vm).await?;
        found.push(Entry { pipeline, vm });
    }
    Ok(found)
}

async fn view(machine: &Machine, client: &Client, asked: &Pipeline) -> Result<String, Failure> {
    let found = entries(client, asked.vm.as_deref()).await?;
    describe(&found, asked, timestamp(machine.clock.wall())?)
}

fn describe(found: &[Entry], asked: &Pipeline, now: Timestamp) -> Result<String, Failure> {
    if found.is_empty() {
        return Ok("no VM is running a job.".to_owned());
    }
    // With several instances a job may be on only one of them.
    let is_only = asked.vm.is_some() || found.len() == 1;
    let mut blocks = Vec::new();
    for Entry { pipeline, vm } in found {
        let Some(pipeline) = pipeline else {
            blocks.push(format!("{vm}: no job is running."));
            continue;
        };
        let job = asked.job.as_deref().map(|asked| (asked, find_job(asked, pipeline)));
        match job {
            Some((asked, None)) if is_only => return Err(no_job(asked, pipeline)),
            Some((_, None)) => {}
            Some((_, job @ Some(_))) => blocks.push(text::report(pipeline, vm, job, now)),
            None => blocks.push(text::report(pipeline, vm, None, now)),
        }
    }
    if blocks.is_empty() {
        let job = asked.job.as_deref().unwrap_or_default();
        return Ok(format!("no job matches '{job}'."));
    }
    Ok(blocks.join("\n\n"))
}

/// Something that is not there.
fn nothing(why: String) -> Failure {
    Failure::new(why, NEEDS_ATTENTION)
}

fn no_job(asked: &str, pipeline: &PipelineDetail) -> Failure {
    let names = names(pipeline.jobs.iter().map(|job| &job.name));
    nothing(format!("no job matches '{asked}'; jobs: {names}"))
}

fn names<'a>(names: impl Iterator<Item = &'a String>) -> String {
    names.map(|name| one_line(name)).collect::<Vec<_>>().join(", ")
}

fn known(vm: &str, status: &FleetStatus) -> Result<String, Failure> {
    let found = status.records.iter().find(|record| record.id == vm);
    let found = found.map(|record| record.id.clone());
    found.ok_or_else(|| nothing(format!("no VM '{vm}' (see: kinhin status)")))
}

fn busy(status: &FleetStatus) -> Vec<String> {
    let is_busy = |record: &&VmRecord| record.phase == VmPhase::Busy || record.job.is_some();
    let busy = status.records.iter().filter(is_busy);
    busy.map(|record| record.id.clone()).collect()
}

/// The job with the id or the name `asked`, or the only one with that in its name.
fn find_job<'a>(asked: &str, pipeline: &'a PipelineDetail) -> Option<&'a PipelineJob> {
    let by_id = pipeline.jobs.iter().find(|job| job.id == asked);
    by_id.or_else(|| find(asked, &pipeline.jobs, |job| &job.name).map(|(_, job)| job))
}

/// The entry with the name `asked` and its place, or the only one with that in its name. Upper and lower case are the same.
fn find<'a, T>(asked: &str, entries: &'a [T], name: impl Fn(&T) -> &str) -> Option<(usize, &'a T)> {
    let asked = asked.to_lowercase();
    let named = || {
        entries
            .iter()
            .enumerate()
            .map(|(at, entry)| (at, entry, name(entry).to_lowercase()))
    };
    if let Some((at, entry, _)) = named().find(|(_, _, name)| *name == asked) {
        return Some((at, entry));
    }
    let mut partly = named().filter(|(_, _, name)| name.contains(&asked));
    let (at, entry, _) = partly.next()?;
    partly.next().is_none().then_some((at, entry))
}

#[cfg(test)]
mod tests;
