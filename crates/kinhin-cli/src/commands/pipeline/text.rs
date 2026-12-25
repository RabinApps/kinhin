//! A pipeline for a person. `PipelineFormatter.swift`.

use kinhin_domain::ForgeId;
use kinhin_schema::rpc::{
    ForgeId as WireForge, PipelineDetail, PipelineGranularity, PipelineJob, PipelineStepState as State,
};
use kinhin_schema::{ReferenceDate, Timestamp};

use crate::commands::live::one_line;

/// The word for `state`, in lower case.
pub(super) fn label(state: &State) -> &str {
    match state {
        State::Pending => "queued",
        state => state.as_str(),
    }
}

/// Whether it will not change any more.
pub(super) fn is_finished(state: &State) -> bool {
    !matches!(state, State::Pending | State::Running | State::Unknown(_))
}

pub(super) fn forge_name(forge: &WireForge) -> &str {
    ForgeId::from_raw(forge.as_str()).map_or_else(|| forge.as_str(), |known| known.display_name())
}

const fn symbol(state: &State) -> &'static str {
    match state {
        State::Pending => "○",
        State::Running => "◐",
        State::Succeeded => "✓",
        State::Failed => "✕",
        State::Skipped => "–",
        State::Cancelled => "⊘",
        State::Unknown(_) => "?",
    }
}

/// The jobs of `pipeline`, which runs on `vm`, with the steps of the instance's own job. With `only`, that job and its
/// steps.
pub(super) fn report(pipeline: &PipelineDetail, vm: &str, only: Option<&PipelineJob>, now: Timestamp) -> String {
    let forge = forge_name(&pipeline.forge);
    let mut lines = vec![format!("{forge} · {}  ({vm})", one_line(&pipeline.title))];
    let sha = pipeline.sha.as_ref().map(|sha| sha.chars().take(7).collect());
    let about = [pipeline.repository.clone(), pipeline.r#ref.clone(), sha];
    let about: Vec<String> = about.into_iter().flatten().collect();
    if !about.is_empty() {
        lines.push(one_line(&about.join(" · ")));
    }
    let url = only.and_then(|job| job.url.as_ref()).or(pipeline.url.as_ref());
    lines.extend(url.map(|url| one_line(url)));
    lines.push(format!("state: {}", label(&pipeline.state)));
    if pipeline.granularity == PipelineGranularity::Job {
        lines.push(format!("note: {forge} reports jobs, not individual steps."));
    }
    lines.push(String::new());
    let jobs = only.map_or(&pipeline.jobs[..], std::slice::from_ref);
    for job in jobs {
        lines.push(job_line(job, now));
        if only.is_none() && !job.is_current {
            continue;
        }
        lines.extend(job.steps.iter().map(|step| {
            let timing = timing(&step.state, step.started_at, step.finished_at, now);
            let timing = timing.map(|timing| format!("  {timing}")).unwrap_or_default();
            format!("    {} {}{timing}", symbol(&step.state), one_line(&step.name))
        }));
        if only.is_some() && job.steps.is_empty() {
            lines.push(format!("    {forge} exposes no steps for this job."));
        }
    }
    lines.join("\n")
}

fn job_line(job: &PipelineJob, now: Timestamp) -> String {
    let label = label(&job.state);
    let mut letters = label.chars();
    let first = letters.next().map(|first| first.to_ascii_uppercase());
    let label = first.into_iter().chain(letters).collect();
    let facts = [
        Some(label),
        timing(&job.state, job.started_at, job.finished_at, now),
        job.is_current.then(|| "this VM".to_owned()),
    ];
    let facts: Vec<String> = facts.into_iter().flatten().collect();
    format!(
        "{} {}  [{}]",
        symbol(&job.state),
        one_line(&job.name),
        facts.join(" · ")
    )
}

/// How long it runs or took, and since when.
fn timing(
    state: &State,
    started: Option<ReferenceDate>,
    finished: Option<ReferenceDate>,
    now: Timestamp,
) -> Option<String> {
    let started = started.filter(|_| *state != State::Pending)?.timestamp();
    let (end, word) = if is_finished(state) {
        // Until now would go on for ever.
        (finished?.timestamp(), "finished")
    } else {
        (now, "started")
    };
    let since = if is_finished(state) { end } else { started };
    let (took, since) = (seconds(started, end), seconds(since, now));
    Some(format!("{} · {word} {}", duration(took), ago(since)))
}

/// Whole seconds; none when the clocks disagree.
fn seconds(from: Timestamp, to: Timestamp) -> u64 {
    let seconds = std::time::Duration::try_from_secs_f64(to.seconds_since(from));
    seconds.unwrap_or_default().as_secs()
}

/// `45s`, `1m 12s` or `1h 02m`.
fn duration(seconds: u64) -> String {
    match seconds {
        0..60 => format!("{seconds}s"),
        60..3_600 => format!("{}m {:02}s", seconds / 60, seconds % 60),
        3_600.. => format!("{}h {:02}m", seconds / 3_600, seconds % 3_600 / 60),
    }
}

fn ago(seconds: u64) -> String {
    match seconds {
        0..3 => "just now".to_owned(),
        3..60 => format!("{seconds}s ago"),
        60..3_600 => format!("{}m ago", seconds / 60),
        3_600..86_400 => format!("{}h ago", seconds / 3_600),
        86_400.. => format!("{}d ago", seconds / 86_400),
    }
}
