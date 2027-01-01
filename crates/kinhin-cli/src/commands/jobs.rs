//! `jobs` and `queue`: what runs, what waits, and where each job comes from. `JobsCommand.swift`.
//!
//! The queue is first in, first out by the date at which the forge made each job.

mod found;

use kinhin_daemon::{Client, Error};
use kinhin_domain::JobResources;
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{self, FleetJobsReportEntry};
use serde::Serialize;
use tokio::time::sleep;

use super::live::{REFRESH, one_line, until_left};
use super::status::timestamp;
use crate::arguments::{Jobs, Shown};
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;
use crate::report::age;
use found::Found;

/// Which half to show.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum View {
    All,
    Running,
    Queued,
}

impl View {
    pub(super) const fn of(jobs: &Jobs) -> Self {
        match (jobs.running, jobs.queued) {
            (true, _) => Self::Running,
            (false, true) => Self::Queued,
            (false, false) => Self::All,
        }
    }
}

/// What `--json` prints: whether a daemon answered, and the jobs when one did.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Document {
    daemon_running: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    jobs: Option<Found>,
}

/// The jobs of the daemon that `client` reaches, of one forge account when `forge` names it.
pub(super) async fn document(client: &Client, view: View, forge: Option<&str>) -> Result<Document, Failure> {
    let status = match client.status(true).await {
        Ok(status) => Some(status),
        Err(Error::ConnectionFailed { .. }) => None,
        Err(error) => return Err(Failure::new(error.to_string(), RUNTIME)),
    };
    let jobs = status.map(|status| Found::new(status).of_forge(forge).only(view));
    Ok(Document {
        daemon_running: jobs.is_some(),
        jobs,
    })
}

/// Exits with 0 when a daemon answers and with 1 when none runs.
pub(super) async fn run(machine: Machine, view: View, asked: &Shown, output: &mut Output) -> Result<u8, Failure> {
    if !asked.watch {
        return show(&machine, view, asked, output).await;
    }
    let work = async {
        loop {
            show(&machine, view, asked, output).await?;
            sleep(REFRESH).await;
        }
    };
    until_left(&machine, work).await
}

async fn show(machine: &Machine, view: View, asked: &Shown, output: &mut Output) -> Result<u8, Failure> {
    let found = document(&machine.client(), view, asked.forge.as_deref()).await?;
    let now = timestamp(machine.clock.wall())?;
    if asked.watch && !asked.json {
        output.clear_screen("");
    }
    match &found.jobs {
        _ if asked.json => output.print_json(&found),
        Some(jobs) => output.print(&text(jobs, view, now)),
        None => output.print("daemon: not running"),
    }
    Ok(if found.daemon_running { 0 } else { NEEDS_ATTENTION })
}

fn text(found: &Found, view: View, now: Timestamp) -> String {
    let running = (view != View::Queued).then(|| running(found, now));
    let queued = (view != View::Running).then(|| queued(found, now));
    let sections: Vec<_> = running.into_iter().chain(queued).collect();
    sections.join("\n\n")
}

fn running(found: &Found, now: Timestamp) -> String {
    let named = found.running.iter().map(|job| {
        vec![
            job.name.clone(),
            or_dash(job.repo.as_deref()),
            or_dash(Some(job.forge.as_str()).filter(|forge| !forge.is_empty())),
            or_dash(job.runner.as_deref().or(job.vm.as_deref())),
            or_dash(job.started_at.map(|started| duration(age(now, started))).as_deref()),
        ]
    });
    let unnamed = found.unattributed_busy.iter().map(|vm| {
        let row = ["(job not named yet)", "-", "-", vm, "-"];
        row.map(str::to_owned).to_vec()
    });
    let rows: Vec<_> = named.chain(unnamed).collect();
    if rows.is_empty() {
        return "running (0)\n  none".to_owned();
    }
    let heading = format!("running ({})", rows.len());
    let titles = ["JOB", "REPO", "FORGE", "ON", "RUNNING"].map(Some);
    [vec![heading], table(&titles, rows)].concat().join("\n")
}

fn queued(found: &Found, now: Timestamp) -> String {
    let (depth, jobs) = (found.queue_depth, &found.queued);
    if depth <= 0 && jobs.is_empty() {
        return "queued (0)\n  none".to_owned();
    }
    let mut lines = vec![format!("queued ({depth}) · oldest first")];
    if jobs.is_empty() {
        lines.push(format!(
            "  {depth} waiting; this daemon does not list them (update kinhin to see them)"
        ));
        return lines.join("\n");
    }
    // Older daemons send neither the image nor the id.
    let image = jobs.iter().any(|job| job.image.is_some()).then_some("IMAGE");
    // Only while a waiting job asks for its own (`job_resources:`).
    let size = jobs.iter().any(|job| job.resources.is_some()).then_some("SIZE");
    let id = jobs.iter().any(|job| job.id.is_some()).then_some("ID");
    let titles = [
        Some("#"),
        Some("JOB"),
        Some("REPO"),
        Some("FORGE"),
        image,
        size,
        Some("WAITING"),
        id,
    ];
    let rows = jobs.iter().map(|job| queued_row(job, now)).collect();
    lines.extend(table(&titles, rows));
    // Without a word one would wait for a pin that cannot work.
    lines.extend(jobs.iter().filter_map(|job| {
        let (name, id) = (one_line(&job.name), one_line(job.id.as_ref().unwrap_or(&job.forge)));
        Some(format!(
            "  unservable: {name} ({id}): {}",
            one_line(job.unservable.as_ref()?)
        ))
    }));
    let hidden = depth.saturating_sub(i64::try_from(jobs.len()).unwrap_or(i64::MAX));
    if hidden > 0 && !found.queue_by_forge.is_empty() {
        lines.push(format!("  … and {hidden} more"));
    }
    lines.join("\n")
}

fn queued_row(job: &FleetJobsReportEntry, now: Timestamp) -> Vec<String> {
    let place = if job.pinned == Some(true) {
        "▲ next".to_owned()
    } else {
        or_dash(job.position.map(|position| format!("#{position}")).as_deref())
    };
    vec![
        place,
        job.name.clone(),
        or_dash(job.repo.as_deref()),
        job.forge.clone(),
        or_dash(job.image.as_deref()),
        or_dash(job.resources.as_ref().map(size).as_deref()),
        or_dash(job.enqueued_at.map(|enqueued| duration(age(now, enqueued))).as_deref()),
        or_dash(job.id.as_deref()),
    ]
}

/// `8 CPUs and 16 GB of memory`.
fn size(asked: &rpc::JobResources) -> String {
    let &rpc::JobResources { cpus, memory_gb } = asked;
    JobResources { cpus, memory_gb }.summary()
}

fn or_dash(text: Option<&str>) -> String {
    text.unwrap_or("-").to_owned()
}

/// The lines of a table with two spaces before it and between its columns. A column without a title is left out.
fn table(titles: &[Option<&str>], rows: Vec<Vec<String>>) -> Vec<String> {
    let head = titles
        .iter()
        .map(|title| title.unwrap_or_default().to_owned())
        .collect();
    let rows = std::iter::once(head).chain(rows);
    let shown = |row: Vec<String>| -> Vec<String> {
        let cells = row.iter().zip(titles).filter(|(_, title)| title.is_some());
        cells.map(|(cell, _)| one_line(cell)).collect()
    };
    let rows: Vec<_> = rows.map(shown).collect();
    let mut widths = vec![0; titles.len()];
    for row in &rows {
        for (width, cell) in widths.iter_mut().zip(row) {
            *width = cell.chars().count().max(*width);
        }
    }
    let line = |row: &Vec<String>| {
        let cells = row.iter().zip(&widths).map(|(cell, &width)| format!("  {cell:width$}"));
        cells.collect::<String>().trim_end().to_owned()
    };
    rows.iter().map(line).collect()
}

/// `45s`, `3m12s` or `2h05m`.
fn duration(seconds: i64) -> String {
    match seconds {
        ..60 => format!("{seconds}s"),
        60..3_600 => format!("{}m{:02}s", seconds / 60, seconds % 60),
        3_600.. => format!("{}h{:02}m", seconds / 3_600, seconds % 3_600 / 60),
    }
}
