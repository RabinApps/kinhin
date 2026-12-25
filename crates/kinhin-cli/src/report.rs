//! The fleet's status for a person. `FleetStatusFormatter.report` and the parts of `FleetStatus` it needs.

use std::collections::BTreeMap;

use kinhin_domain::counted;
use kinhin_schema::rpc::{FleetStatus, HostUsage, ResourceUsage, RunningJobStamp, VmPhase, VmRecord};
use kinhin_schema::{ReferenceDate, Timestamp};

/// `PollCadence.Slowdown.apiBudget`.
const API_BUDGET: &str = "API budget low";
/// How much of an instance's error is shown.
const ERROR_CHARACTERS: usize = 120;

/// Seconds since a forge last answered with its queue.
pub(crate) fn queue_age(status: &FleetStatus, now: Timestamp) -> Option<i64> {
    status.queue_polled_at.map(|polled| age(now, polled))
}

/// The lines of `status`, instances included.
pub(crate) fn report(status: &FleetStatus, now: Timestamp) -> String {
    let records = &status.records;
    let running = |counts: &&BTreeMap<String, i64>| !counts.is_empty() && records.iter().any(is_active);
    let queued = |counts: &&BTreeMap<String, i64>| !counts.is_empty() && (status.queue_depth > 0 || counts.len() > 1);
    let head = [
        Some(format!("engine:    {}", state(status))),
        (status.draining == Some(true)).then(|| {
            "draining:  no new instances or task runs while a restart waits (`kinhin resume` lifts it)".to_owned()
        }),
        status
            .running_tasks
            .filter(|tasks| *tasks > 0)
            .map(|tasks| format!("tasks:     {tasks} running")),
        (status.paused && status.auto_resume == Some(true)).then(|| format!("auto-resume: on — {}", release(status))),
        queue_line(status, now),
        status
            .host
            .as_ref()
            .map(|host| format!("host:      {}", host_line(host))),
        rate_limit_note(status, now).map(|note| format!("rate limit: {note}")),
        Some(format!(
            "repo:      (see config)   queue: {}   desired: {}   capacity cap: {}",
            status.queue_depth, status.desired, status.capacity_cap
        )),
        Some(format!(
            "job slots: {} (VM cap × runners_per_vm, where isolation allows it)",
            counted(status.job_capacity, "concurrent job", "concurrent jobs")
        )),
        status
            .queue_by_repo
            .as_ref()
            .filter(queued)
            .map(|counts| format!("queue by repo: {}", by_repository(counts))),
        status
            .running_by_repo
            .as_ref()
            .filter(running)
            .map(|counts| format!("running by repo: {}", by_repository(counts))),
        status.last_error.as_ref().map(|error| format!("last error: {error}")),
        Some(if records.is_empty() { "no VMs" } else { "VMs:" }.to_owned()),
    ];
    let instances = records.iter().map(|record| instance_line(record, now));
    head.into_iter()
        .flatten()
        .chain(instances)
        .collect::<Vec<_>>()
        .join("\n")
}

fn state(status: &FleetStatus) -> &'static str {
    match (status.running, status.paused) {
        (false, _) => "stopped",
        (true, true) => "paused",
        (true, false) => "running",
    }
}

fn is_active(record: &VmRecord) -> bool {
    !matches!(record.phase, VmPhase::Deleting | VmPhase::Failed)
}

fn release(status: &FleetStatus) -> String {
    status.poll_interval.map_or_else(
        || "the fleet releases itself when the queue is empty".to_owned(),
        |poll| format!("re-checks the queue every {poll}s and resumes once it's empty"),
    )
}

fn queue_line(status: &FleetStatus, now: Timestamp) -> Option<String> {
    let age = queue_age(status, now)?;
    let cadence = status.current_poll_interval.or(status.poll_interval).unwrap_or(0);
    let stale = if age > cadence {
        " (stale — a forge poll failed or the engine is stopped)"
    } else {
        ""
    };
    let slowed = status.poll_slowdown.as_ref().zip(status.current_poll_interval);
    let slowed = slowed.map(|(reason, current)| format!(" · checking every {current}s ({reason})"));
    Some(format!("queue age:  {age}s old{stale}{}", slowed.unwrap_or_default()))
}

/// The processor is left out until it was measured twice.
fn host_line(host: &HostUsage) -> String {
    let cpu = host.cpu_percent.map(|cpu| format!("CPU {}% · ", cpu.round()));
    format!(
        "{}RAM {:.1}/{} GB",
        cpu.unwrap_or_default(),
        host.memory_used_gb,
        host.memory_total_gb.round()
    )
}

/// The reason is checked too: older daemons also give the reset time when the fleet is only idle.
fn rate_limit_note(status: &FleetStatus, now: Timestamp) -> Option<String> {
    let is_low = status.poll_slowdown.as_deref() == Some(API_BUDGET);
    let reset = status.rate_limit_reset_at.map(ReferenceDate::timestamp);
    let reset = reset.filter(|reset| is_low && *reset > now)?.to_iso8601();
    // The time of day, without the date and the seconds.
    let time = reset.get(11..16).unwrap_or(&reset);
    Some(format!(
        "forge API budget is running low; polling is slowed until it resets at {time} UTC"
    ))
}

/// `acme/api ×3, acme/web ×1`, the busiest first.
fn by_repository(counts: &BTreeMap<String, i64>) -> String {
    let mut counts: Vec<_> = counts.iter().collect();
    counts.sort_by_key(|(_, count)| std::cmp::Reverse(**count));
    let counts = counts
        .iter()
        .map(|(repository, count)| format!("{repository} ×{count}"));
    counts.collect::<Vec<_>>().join(", ")
}

fn instance_line(record: &VmRecord, now: Timestamp) -> String {
    let platform = record.platform.as_ref().filter(|platform| *platform != "github");
    let repositories = record.repos.as_ref().filter(|repositories| !repositories.is_empty());
    let parts = [
        platform.map(|platform| format!(" [{platform}]")),
        record.ip.as_ref().map(|ip| format!("  ip={ip}")),
        record.pool.as_ref().map(|pool| format!("  pool={pool}")),
        Some(format!("  up={}s", age(now, record.created_at))),
        jobs(record),
        repositories.map(|repositories| format!("  repos={}", repositories.join(","))),
        record.usage.as_ref().and_then(usage).map(|usage| format!("  {usage}")),
        record
            .error
            .as_ref()
            .map(|error| format!("  error={}", error.chars().take(ERROR_CHARACTERS).collect::<String>())),
    ];
    let parts: String = parts.into_iter().flatten().collect();
    format!("  {}  {}{parts}", record.id, record.phase.as_str())
}

/// What runs on an instance: each job with its runner when there are several. A daemon from before `runningJobs` only
/// tells the name of one.
fn jobs(record: &VmRecord) -> Option<String> {
    let named = |stamp: &RunningJobStamp| format!("{}:{}", stamp.runner, stamp.job);
    let unknown = || Some(format!("  job unknown: {}", record.unattributed_reason.as_ref()?));
    match record.running_jobs.as_deref().unwrap_or_default() {
        [] => record.job.as_ref().map(|job| format!("  job={job}")).or_else(unknown),
        [one] => Some(format!("  job={}", one.job)),
        several => {
            let several: Vec<_> = several.iter().map(named).collect();
            Some(format!("  jobs={}", several.join(",")))
        }
    }
}

/// `CPU 120% · RAM 3.2/8 GB`. A container's percentage is of one core, so it can be over 100.
fn usage(usage: &ResourceUsage) -> Option<String> {
    let gigabytes = |megabytes: i64| i32::try_from(megabytes).map_or(f64::INFINITY, f64::from) / 1024.0;
    let cpu = usage.cpu_percent.map(|cpu| format!("CPU {}%", cpu.round()));
    let limit = usage.memory_limit_mb.filter(|limit| *limit > 0);
    let limit = limit.map(|limit| format!("/{}", (gigabytes(limit) * 10.0).round() / 10.0));
    let memory = usage
        .memory_used_mb
        .map(|used| format!("RAM {:.1}{} GB", gigabytes(used), limit.unwrap_or_default()));
    let parts: Vec<_> = [cpu, memory].into_iter().flatten().collect();
    (!parts.is_empty()).then(|| parts.join(" · "))
}

/// Whole seconds from `then` to `now`; none when the clocks disagree.
pub(crate) fn age(now: Timestamp, then: ReferenceDate) -> i64 {
    let seconds = std::time::Duration::try_from_secs_f64(now.seconds_since(then.timestamp()));
    seconds.map_or(0, |seconds| i64::try_from(seconds.as_secs()).unwrap_or(i64::MAX))
}

#[cfg(test)]
mod tests;
