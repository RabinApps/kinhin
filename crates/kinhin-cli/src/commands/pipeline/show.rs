//! The output of a step or a job. `PipelineCommand.showOutput`.

use std::time::Duration;

use kinhin_core::redact::LogRedactor;
use kinhin_daemon::Client;
use kinhin_domain::Redactor;
use kinhin_schema::rpc::{FleetStatus, PipelineDetail, PipelineJob, PipelineLogRequest, PipelineStepState};
use tokio::time::sleep;

use super::follow::Follower;
use super::text::{forge_name, is_finished, label};
use super::{busy, find, find_job, known, names, no_job, nothing};
use crate::arguments::Pipeline;
use crate::commands::live::{clean, one_line, with_dates};
use crate::failure::Failure;
use crate::output::Output;

/// How often the daemon is asked for more.
const PAUSE: Duration = Duration::from_millis(1_500);

/// What to show the output of.
struct Target<'a> {
    job: &'a PipelineJob,
    step: Option<usize>,
    state: &'a PipelineStepState,
    title: String,
}

/// Prints it, and with `--follow` what comes until it is finished. What is not output goes to standard error, so that the
/// output can go into a file.
pub(super) async fn output(
    client: &Client,
    asked: &Pipeline,
    redactor: &LogRedactor,
    output: &mut Output,
) -> Result<u8, Failure> {
    let vm = instance(asked, &client.status(true).await?)?;
    let mut follower = Follower::default();
    let mut is_announced = false;
    loop {
        let Some(pipeline) = client.pipeline_detail(&vm).await? else {
            if is_announced {
                output.note("(job finished)");
            } else {
                output.note(&format!("{vm}: no job is running."));
            }
            return Ok(0);
        };
        let target = target(asked, &pipeline)?;
        let request = PipelineLogRequest {
            id: vm.clone(),
            job_id: target.job.id.clone(),
            step_index: target.step.and_then(|step| i64::try_from(step).ok()),
        };
        // The daemon masks what it knows. A forge can say more.
        let log = client.pipeline_log(&request).await?.map(|mut log| {
            log.text = if asked.json {
                redactor.redact(&log.text)
            } else {
                clean(&log.text, redactor)
            };
            log
        });
        if asked.json {
            output.print_json(&with_dates(serde_json::to_value(log).unwrap_or_default()));
            return Ok(0);
        }
        let state = label(target.state);
        if !is_announced {
            is_announced = true;
            output.note(&format!("── {} · {state} ──", target.title));
            if log.is_none() {
                let (forge, what) = (
                    forge_name(&pipeline.forge),
                    if target.step.is_some() { "step" } else { "job" },
                );
                output.note(&format!("{forge} has no output for this {what} (yet)."));
            }
        }
        if let Some(log) = log {
            if log.truncated && follower.is_empty() {
                output.note("(showing only the most recent output)");
            }
            let news = follower.news(&log.text);
            if !news.is_empty() {
                output.print(news.strip_suffix('\n').unwrap_or(&news));
            }
        }
        if !asked.output.follow {
            return Ok(0);
        }
        if is_finished(target.state) {
            output.note(&format!("── {state} ──"));
            return Ok(0);
        }
        sleep(PAUSE).await;
    }
}

/// The instance that was named, or else the only busy one.
fn instance(asked: &Pipeline, status: &FleetStatus) -> Result<String, Failure> {
    if let Some(vm) = &asked.vm {
        return known(vm, status);
    }
    let busy = busy(status);
    match &busy[..] {
        [] => Err(nothing("no VM is running a job".to_owned())),
        [one] => Ok(one.clone()),
        several => Err(nothing(format!(
            "name a VM (kinhin pipeline VM …); busy: {}",
            several.join(", ")
        ))),
    }
}

/// The job that was named, or else the instance's own, and in it the step.
fn target<'a>(asked: &Pipeline, pipeline: &'a PipelineDetail) -> Result<Target<'a>, Failure> {
    let job = match &asked.job {
        Some(name) => find_job(name, pipeline).ok_or_else(|| no_job(name, pipeline))?,
        None => pipeline
            .jobs
            .iter()
            .find(|job| job.is_current)
            .or(pipeline.jobs.first())
            .ok_or_else(|| nothing("no job matches ''; jobs: ".to_owned()))?,
    };
    let title = one_line(&job.name);
    let Some(name) = &asked.output.step else {
        return Ok(Target {
            job,
            step: None,
            state: &job.state,
            title,
        });
    };
    // People count from 1.
    let found = match name.parse::<usize>() {
        Ok(number) => job.steps.iter().enumerate().find(|(at, _)| at + 1 == number),
        Err(_) => find(name, &job.steps, |step| &step.name),
    };
    let (at, step) = found.ok_or_else(|| {
        let names = names(job.steps.iter().map(|step| &step.name));
        nothing(format!("no step matches '{name}'; steps: {names}"))
    })?;
    Ok(Target {
        job,
        step: Some(at),
        state: &step.state,
        title: format!("{title} › {}", one_line(&step.name)),
    })
}
