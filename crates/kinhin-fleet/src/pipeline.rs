//! The pipeline an instance works on, and its output. `FleetEngine+Pipeline.swift`.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{
    Forge, PipelineDetail, PipelineGranularity, PipelineJob, PipelineLog, PipelineLogScope, PipelineStep,
    PipelineStepState, ReferenceDate, RunningJobStamp, VmPhase, VmRecord,
};
use kinhin_forges::clean_log;
use tokio::time::Instant;

use crate::error::ActionError;
use crate::fleet::Fleet;
use crate::live_log::Wanted;
use crate::lock::lock;

/// How long an answer is used again.
const FRESH: Duration = Duration::from_secs(2);
/// Beyond this many entries the ones older than [`USEFUL`] are dropped.
const KEPT: usize = 64;
const USEFUL: Duration = Duration::from_mins(1);

/// What the forges answered last about each instance, `None` included. Its lock is a leaf, held to look up or add one.
#[derive(Default)]
pub(crate) struct PipelineCache(Mutex<BTreeMap<String, Entry>>);

#[derive(Clone)]
struct Entry {
    asked: Instant,
    detail: Option<PipelineDetail>,
}

impl PipelineCache {
    fn get(&self, id: &str, longest: Duration) -> Option<Entry> {
        let entries = lock(&self.0);
        entries.get(id).filter(|entry| entry.asked.elapsed() < longest).cloned()
    }

    fn put(&self, id: &str, detail: Option<PipelineDetail>) {
        let mut entries = lock(&self.0);
        let asked = Instant::now();
        entries.insert(id.to_owned(), Entry { asked, detail });
        if entries.len() > KEPT {
            entries.retain(|_, entry| entry.asked.elapsed() < USEFUL);
        }
    }
}

/// `detail` with the start of `record`'s own job, for a forge that does not tell it. Only for who shows it: this one is by
/// the clock of this machine, and the log is looked up by that of the forge.
fn with_start(mut detail: PipelineDetail, record: &VmRecord) -> PipelineDetail {
    let stamps = record.running_jobs.as_deref().unwrap_or_default();
    for job in detail.jobs.iter_mut().filter(|job| job.is_current) {
        // An instance with one runner has one job, whatever its forge calls it.
        let is_own = |stamp: &&RunningJobStamp| stamps.len() == 1 || job.runner_name.as_ref() == Some(&stamp.runner);
        let start = stamps.iter().find(is_own).and_then(|stamp| stamp.started_at);
        job.started_at = job.started_at.or(start);
    }
    detail
}

impl Fleet {
    /// The pipeline with the estimates of the time it needs.
    pub(crate) async fn pipeline_detail(&self, id: &str) -> Result<Option<PipelineDetail>, ActionError> {
        let record = self.named(id)?;
        let Some(forge) = self.forge_of_busy(&record) else {
            return Ok(None);
        };
        match self.plain_detail(&*forge, &record).await? {
            Some(detail) => Ok(Some(self.with_estimates(with_start(detail, &record), &record).await)),
            None => Ok(None),
        }
    }

    async fn plain_detail(&self, forge: &dyn Forge, record: &VmRecord) -> Result<Option<PipelineDetail>, ActionError> {
        let detail = self.forge_detail(forge, record).await?;
        Ok(detail.or_else(|| self.streamed_detail(forge, record)))
    }

    pub(crate) async fn pipeline_log(
        &self,
        id: &str,
        job: &str,
        step: Option<&str>,
    ) -> Result<Option<PipelineLog>, ActionError> {
        let record = self.named(id)?;
        let Some(forge) = self.forge_of_busy(&record) else {
            return Ok(None);
        };
        let Some(detail) = self.plain_detail(&*forge, &record).await? else {
            return Ok(None);
        };
        let unknown = || ActionError::UnknownPipelineJob(job.to_owned());
        let job = detail.jobs.iter().find(|found| found.id == job).ok_or_else(unknown)?;
        let at = |step: &str| step.parse::<usize>().ok().and_then(|index| job.steps.get(index));
        let step = step.map(|step| at(step).ok_or_else(unknown)).transpose()?;
        let log = forge.pipeline_log(job, step).await?;
        // The log of a job that has just started is empty.
        let log = log.filter(|log| !log.text.is_empty());
        Ok(log.or_else(|| self.streamed_log(&record, job, step)))
    }

    /// A pipeline of one job for an instance whose forge says nothing about its job, as an older Gitea, but whose output
    /// arrives from the inside.
    fn streamed_detail(&self, forge: &dyn Forge, record: &VmRecord) -> Option<PipelineDetail> {
        self.live_logs
            .read(&record.id, Wanted::default(), &self.parts.redactor)?;
        let name = record.job.as_deref().unwrap_or("Job");
        let job = PipelineJob {
            is_current: true,
            ..PipelineJob::new("streamed", name, PipelineStepState::Running)
        };
        Some(PipelineDetail {
            repository: record.repos.as_ref().and_then(|repos| repos.first().cloned()),
            granularity: PipelineGranularity::Job,
            ..PipelineDetail::new(forge.id(), name, vec![job], self.now.get())
        })
    }

    /// The output that arrives from inside the instance, for a job whose forge has none yet, or never, as Gitea. For a
    /// step that runs that is what runs now. Any other step shows everything, because nothing says which part is its.
    fn streamed_log(&self, record: &VmRecord, job: &PipelineJob, step: Option<&PipelineStep>) -> Option<PipelineLog> {
        let is_running = |state| state == PipelineStepState::Running;
        let runner = self.runner_of(record, job).filter(|_| is_running(job.state))?;
        let is_step = step.is_some_and(|step| is_running(step.state));
        let wanted = Wanted {
            runner: Some(runner),
            // An earlier job of this runner wrote its last page before.
            since: job.started_at.map(ReferenceDate::timestamp),
            only_current: is_step,
        };
        let (text, truncated) = clean_log(&self.live_logs.read(&record.id, wanted, &self.parts.redactor)?);
        Some(PipelineLog {
            text,
            scope: if is_step {
                PipelineLogScope::Step
            } else {
                PipelineLogScope::Job
            },
            truncated,
            fetched_at: self.now.get().into(),
        })
    }

    /// Which runner of the instance, from 1, has `job`. When the forge names none, that is clear only for an instance with
    /// one.
    fn runner_of(&self, record: &VmRecord, job: &PipelineJob) -> Option<usize> {
        let names = self.runner_names(record);
        let place = match &job.runner_name {
            Some(runner) => names.iter().position(|name| name == runner),
            None => (job.is_current && names.len() == 1).then_some(0),
        };
        place.map(|place| place + 1)
    }

    fn named(&self, id: &str) -> Result<VmRecord, ActionError> {
        let is_name = self.parts.naming.instance_id(id).is_ok();
        let record = self.store.get(id).filter(|_| is_name);
        record.ok_or_else(|| ActionError::UnknownVm(id.to_owned()))
    }

    /// The forge of an instance that has a job.
    fn forge_of_busy(&self, record: &VmRecord) -> Option<Arc<dyn Forge>> {
        let has_job = record.phase == VmPhase::Busy || record.job.is_some();
        let account = record.platform.as_deref().filter(|_| has_job)?;
        self.forge(account)
    }

    async fn forge_detail(&self, forge: &dyn Forge, record: &VmRecord) -> Result<Option<PipelineDetail>, ActionError> {
        if let Some(entry) = self.pipelines.get(&record.id, FRESH) {
            return Ok(entry.detail);
        }
        if forge.rate_limit().is_some_and(|limit| limit.is_low()) {
            let entry = self.pipelines.get(&record.id, Duration::MAX);
            return Ok(entry.and_then(|entry| entry.detail));
        }
        let repository = record.repos.as_ref().and_then(|repos| repos.first());
        let mut found = None;
        for runner in self.runner_names(record) {
            found = forge.pipeline_detail(&runner, repository.map(String::as_str)).await?;
            if found.is_some() {
                break;
            }
        }
        self.pipelines.put(&record.id, found.clone());
        Ok(found)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn many_old_answers_are_dropped() {
        let cache = PipelineCache::default();
        for index in 0..KEPT {
            cache.put(&index.to_string(), None);
        }
        tokio::time::advance(USEFUL).await;
        assert!(cache.get("0", Duration::MAX).is_some());
        assert!(cache.get("0", FRESH).is_none());
        cache.put("new", None);
        assert!(cache.get("0", Duration::MAX).is_none());
        assert!(cache.get("new", FRESH).is_some());
    }
    #[test]
    fn each_of_several_jobs_has_the_start_of_its_own_runner() {
        let job = |runner: &str| {
            serde_json::json!({
                "id": runner, "name": "build", "state": "running", "steps": [], "isCurrent": true, "runnerName": runner
            })
        };
        let detail = serde_json::json!({
            "forge": "gitea", "title": "CI", "state": "running", "granularity": "job", "fetchedAt": 0.0,
            "jobs": [job("one-r1"), job("one-r2"), job("one-r3")]
        });
        let record = serde_json::json!({
            "id": "one", "phase": "busy", "createdAt": 0.0, "updatedAt": 0.0, "runningJobs": [
                {"runner": "one-r1", "job": "build", "startedAt": 1.0},
                {"runner": "one-r2", "job": "build", "startedAt": 2.0},
            ]
        });
        let record: VmRecord = serde_json::from_value(record).unwrap();
        let detail = with_start(serde_json::from_value(detail).unwrap(), &record);
        let detail = serde_json::to_value(detail).unwrap();
        assert_eq!(detail["jobs"][0]["startedAt"], 1.0);
        assert_eq!(detail["jobs"][1]["startedAt"], 2.0);
        assert!(detail["jobs"][2].get("startedAt").is_none());
    }
}
