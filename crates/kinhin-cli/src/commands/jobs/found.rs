//! The jobs that a status tells about. `FleetJobsReport.swift`.

use std::collections::BTreeMap;

use kinhin_schema::ReferenceDate;
use kinhin_schema::rpc::{FleetJobsReportEntry, FleetStatus, VmPhase, VmRecord};
use serde::{Serialize, Serializer};

use super::View;
use crate::commands::live::with_dates;

/// What runs and what waits.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Found {
    /// Whether the forges were asked yet.
    polled: bool,
    pub(super) queue_by_forge: BTreeMap<String, i64>,
    /// How many wait. The daemon may list fewer.
    pub(super) queue_depth: i64,
    #[serde(serialize_with = "entries")]
    pub(super) queued: Vec<FleetJobsReportEntry>,
    #[serde(serialize_with = "entries")]
    pub(super) running: Vec<FleetJobsReportEntry>,
    /// The instances that have a job which the forge has not named yet.
    pub(super) unattributed_busy: Vec<String>,
}

fn entries<S: Serializer>(jobs: &[FleetJobsReportEntry], to: S) -> Result<S::Ok, S::Error> {
    let jobs = jobs.iter().map(|job| serde_json::to_value(job).unwrap_or_default());
    to.collect_seq(jobs.map(with_dates))
}

/// Orders by a date, with those that have none last.
fn earliest(date: Option<ReferenceDate>) -> (bool, Option<ReferenceDate>) {
    (date.is_none(), date)
}

impl Found {
    pub(super) fn new(status: FleetStatus) -> Self {
        let mut running: Vec<_> = status.records.iter().flat_map(running_on).collect();
        running.sort_by_key(|job| earliest(job.started_at));
        let is_unnamed = |record: &&VmRecord| record.phase == VmPhase::Busy && running_on(record).is_empty();
        let unnamed = status.records.iter().filter(is_unnamed);
        let mut unattributed_busy: Vec<_> = unnamed.map(|record| record.id.clone()).collect();
        unattributed_busy.sort();
        // The depth of the status also counts the jobs of a scale set until they end.
        let waiting = status.queue_by_forge.as_ref().map(|counts| counts.values().sum());
        Self {
            polled: status.queue_polled_at.is_some(),
            queue_depth: waiting.unwrap_or(status.queue_depth),
            queue_by_forge: status.queue_by_forge.unwrap_or_default(),
            queued: status.queued_jobs.unwrap_or_default(),
            running,
            unattributed_busy,
        }
    }

    /// Only the jobs of the account `forge`, if there is one. Upper and lower case are the same.
    pub(super) fn of_forge(mut self, forge: Option<&str>) -> Self {
        let Some(forge) = forge.map(str::to_lowercase) else {
            return self;
        };
        let is_its = |name: &str| name.to_lowercase() == forge;
        self.running.retain(|job| is_its(&job.forge));
        self.queued.retain(|job| is_its(&job.forge));
        self.queued.sort_by_key(|job| earliest(job.enqueued_at));
        for (position, job) in (1..).zip(&mut self.queued) {
            job.position = Some(position);
        }
        self.queue_by_forge.retain(|name, _| is_its(name));
        self.queue_depth = self.queue_by_forge.values().sum();
        // Nobody knows whose they are.
        self.unattributed_busy.clear();
        self
    }

    /// Only the half that `view` shows.
    pub(super) fn only(mut self, view: View) -> Self {
        match view {
            View::All => {}
            View::Running => {
                self.queued.clear();
                self.queue_depth = 0;
                self.queue_by_forge.clear();
            }
            View::Queued => {
                self.running.clear();
                self.unattributed_busy.clear();
            }
        }
        self
    }
}

/// The jobs on an instance. A daemon from before `runningJobs` only tells the name of one.
fn running_on(record: &VmRecord) -> Vec<FleetJobsReportEntry> {
    let entry = |name: &String, runner: &String, repo: Option<String>| FleetJobsReportEntry {
        enqueued_at: None,
        forge: record.platform.clone().unwrap_or_default(),
        id: None,
        image: None,
        name: name.clone(),
        pinned: None,
        pool: None,
        position: None,
        repo,
        resources: None,
        runner: Some(runner.clone()),
        started_at: None,
        unservable: None,
        vm: Some(record.id.clone()),
    };
    let stamps = record.running_jobs.as_deref().unwrap_or_default();
    if let ([], Some(job)) = (stamps, &record.job) {
        let repositories = record.repos.as_ref().map(|repositories| repositories.join(", "));
        let repositories = repositories.filter(|repositories| !repositories.is_empty());
        return vec![entry(job, &record.id, repositories)];
    }
    let stamps = stamps.iter().map(|stamp| FleetJobsReportEntry {
        enqueued_at: stamp.enqueued_at,
        started_at: stamp.started_at,
        ..entry(&stamp.job, &stamp.runner, stamp.repo.clone())
    });
    stamps.collect()
}
