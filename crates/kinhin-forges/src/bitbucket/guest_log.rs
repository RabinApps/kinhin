//! What a runner's own log says about its steps. Bitbucket names no runner on a step, and a short step fits between two
//! looks. Ported from `BitbucketForge+GuestJobs.swift`.

use jiff::civil::DateTime;
use jiff::tz::TimeZone;
use kinhin_bootstrap::shell_quote;
use kinhin_domain::{GuestJobs, JobOutcome, JobResult, Timestamp};

/// Prints how far the guest's clock is from UTC, then the lines about steps in each runner's log, under a [`HEADER`].
const SCRIPT: &str = include_str!("../scripts/bitbucket-guest-jobs.sh").trim_ascii_end();
const HEADER: &str = "KINHIN-RUNNER-LOG";
/// How the lines about steps begin after their time, which is that of the guest.
const STARTED: &str = "Executing step.";
const COMPLETED: &str = "Completing step with result ";
const FINISHED: &str = "Finished executing step.";
/// The most lines of a log that are looked at, and the most bytes of each. The script does the same.
const LINES: usize = 60;
const LINE_BYTES: usize = 200;

/// The script for `runners`. It looks where the registration scripts put a log: for one runner, for several, in a sandbox
/// and on the machine itself.
pub(super) fn script(runners: &[String]) -> String {
    let logs = (1..).zip(runners).flat_map(|(index, runner)| {
        let name = shell_quote(runner);
        [
            format!(r#""$HOME"/bitbucket-runners/{name}/runner.log"#),
            format!("/opt/bitbucket-runners/{name}/runner.log"),
            format!("/opt/bitbucket-runners/run-{index}/runner.log"),
            format!("/opt/kinhin-runners/{name}/runner.log"),
            format!(
                r#""${{KINHIN_SUPPORT_DIR:-$HOME/Library/Application Support/Kinhin}}/host-instances"/*/{name}/runner.log"#
            ),
        ]
    });
    SCRIPT.replace("{{logs}}", &logs.collect::<Vec<_>>().join(" "))
}

/// What the output of the [`script`] says; `None` when it found no log.
pub(super) fn from_output(output: &str) -> Option<GuestJobs> {
    let mut lines = output.lines().filter(|line| !line.is_empty());
    let offset = lines.next()?;
    let lines: Vec<_> = lines.collect();
    let time = |text: &str| {
        let time = jiff::Timestamp::strptime("%Y-%m-%d %H:%M:%S,%f%z", format!("{text}{offset}")).ok()?;
        timestamp(time)
    };
    lines.contains(&HEADER).then(|| read(lines.into_iter(), time))
}

/// What a whole log on this machine says, which is written in the time of `zone`. A step can have written anything into
/// it.
pub(super) fn from_log(log: &[u8], zone: &str) -> GuestJobs {
    let zone = TimeZone::get(zone).ok();
    let time = |text: &str| {
        let time = DateTime::strptime("%Y-%m-%d %H:%M:%S,%f", text).ok()?;
        zone.as_ref()?.to_timestamp(time).ok().and_then(timestamp)
    };
    let is_about_step = |line: &&[u8]| {
        let message = line
            .strip_prefix(b"[")
            .and_then(|line| line.splitn(2, |byte| *byte == b']').nth(1));
        let starts = |start: &&str| message.is_some_and(|message| message.starts_with(format!(" {start}").as_bytes()));
        [STARTED, COMPLETED, FINISHED].iter().any(starts)
    };
    let mut lines: Vec<_> = log
        .split(|byte| *byte == b'\n')
        .rev()
        .filter(is_about_step)
        .take(LINES)
        .map(|line| String::from_utf8_lossy(line.get(..LINE_BYTES).unwrap_or(line)))
        .collect();
    lines.reverse();
    read(lines.iter().map(AsRef::as_ref), time)
}

fn timestamp(time: jiff::Timestamp) -> Option<Timestamp> {
    Timestamp::from_unix_seconds(time.as_duration().as_secs_f64()).ok()
}

/// Goes through the steps of all runners. The last one that ended is the last of the guest.
fn read<'a>(lines: impl Iterator<Item = &'a str>, time: impl Fn(&str) -> Option<Timestamp>) -> GuestJobs {
    let mut jobs = GuestJobs::default();
    let mut current: Option<JobOutcome> = None;
    for line in lines {
        if line == HEADER {
            current = None;
        }
        let Some((at, message)) = line.strip_prefix('[').and_then(|line| line.split_once(']')) else {
            continue;
        };
        let message = message.trim_start_matches(' ');
        if message.starts_with(STARTED) {
            jobs.ran_job = true;
            current = Some(JobOutcome {
                started_at: time(at),
                ..JobOutcome::default()
            });
        } else if let Some(result) = message.strip_prefix(COMPLETED) {
            jobs.ran_job = true;
            if let Some(current) = &mut current {
                current.result = result_in(result);
            }
        } else if message.starts_with(FINISHED)
            && let Some(mut outcome) = current.take()
        {
            outcome.completed_at = time(at);
            let last = jobs.last_outcome.as_ref().and_then(|last| last.completed_at);
            if last <= outcome.completed_at {
                jobs.last_outcome = Some(outcome);
            }
        }
    }
    jobs
}

/// `Result{status=PASSED, error=None}.` A status that is new stays unknown.
fn result_in(text: &str) -> Option<JobResult> {
    let (_, status) = text.split_once("status=")?;
    let status = status.chars().take_while(|c| c.is_alphabetic() || *c == '_');
    match &*status.collect::<String>() {
        "PASSED" => Some(JobResult::Success),
        "FAILED" | "ERROR" => Some(JobResult::Failure),
        "STOPPED" => Some(JobResult::Cancellation),
        _ => None,
    }
}
