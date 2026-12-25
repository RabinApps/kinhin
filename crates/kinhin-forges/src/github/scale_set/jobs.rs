//! What a listener knows of the jobs of its scale set. The state of `GitHubScaleSetListener.swift`, without its requests.

use std::collections::{BTreeMap, BTreeSet, VecDeque};

use kinhin_domain::{ForgeJob, JobCorrelation};

use super::models::{JobEvent, JobEventKind, RequestId, Statistics};

/// How many finished runners are remembered. A runner's name is used once.
const FINISHED_KEPT: usize = 512;

/// How far a job is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Stage {
    /// It goes to whoever acquires it.
    Offered,
    /// This listener acquired it, and no message has said so yet.
    Acquired,
    /// It counts in the statistics: it waits for a runner or has one.
    Assigned,
}

#[derive(Debug)]
struct Job {
    stage: Stage,
    event: JobEvent,
}

/// The jobs that messages told of, and the count that GitHub keeps itself.
#[derive(Debug, Default)]
pub(super) struct Jobs {
    known: BTreeMap<RequestId, Job>,
    /// The last ones are the newest.
    finished: VecDeque<String>,
    assigned: usize,
}

impl Jobs {
    /// Begins again with a new session, which tells nothing about the jobs of the old one but their count.
    pub(super) fn restart(&mut self) {
        self.known.clear();
    }

    /// Takes in the count.
    pub(super) const fn count(&mut self, statistics: Statistics) {
        self.assigned = statistics.total_assigned_jobs;
    }

    /// Takes in what happened. The same event may come again.
    pub(super) fn note(&mut self, event: JobEvent) {
        let request = event.request;
        let stage = match event.kind {
            JobEventKind::Completed => {
                self.known.remove(&request);
                let runner = event.runner_name.filter(|name| !name.is_empty());
                self.finished.extend(runner);
                let surplus = self.finished.len().saturating_sub(FINISHED_KEPT);
                self.finished.drain(..surplus);
                return;
            }
            JobEventKind::Available => Stage::Offered,
            JobEventKind::Assigned | JobEventKind::Started => Stage::Assigned,
        };
        let is_older = self.known.get(&request).is_some_and(|job| job.stage > stage);
        if !is_older {
            self.known.insert(request, Job { stage, event });
        }
    }

    /// The offered jobs that a scale set with `slots` runners can take now, those that wait longest first.
    pub(super) fn takeable(&self, slots: usize) -> Vec<RequestId> {
        let taken = self.at(Stage::Acquired).count() + self.assigned.max(self.at(Stage::Assigned).count());
        let mut offered: Vec<_> = self.at(Stage::Offered).collect();
        offered.sort_by_key(|(_, job)| {
            let queued_at = job.event.queued_at();
            (queued_at.is_none(), queued_at)
        });
        let offered = offered.into_iter().map(|(request, _)| *request);
        offered.take(slots.saturating_sub(taken)).collect()
    }

    /// Of the jobs `asked` for, this scale set got those in `granted`. The others went to somebody else.
    pub(super) fn acquired(&mut self, asked: &[RequestId], granted: &[i64]) {
        for request in asked {
            if granted.contains(&request.0) {
                if let Some(job) = self.known.get_mut(request) {
                    job.stage = Stage::Acquired;
                }
            } else {
                self.known.remove(request);
            }
        }
    }

    fn at(&self, stage: Stage) -> impl Iterator<Item = (&RequestId, &Job)> {
        self.known.iter().filter(move |(_, job)| job.stage == stage)
    }

    /// Every job that needs a runner or has one. GitHub's count decides how many: a job that no message named, such as
    /// one from before a crash, is a placeholder for it, and one whose end no message told is left out.
    pub(super) fn list(&self, repository: Option<&str>) -> Vec<ForgeJob> {
        // The oldest are the likeliest to have ended unseen.
        let assigned: Vec<_> = self.at(Stage::Assigned).collect();
        let surplus = assigned.len().saturating_sub(self.assigned);
        let assigned = assigned.into_iter().skip(surplus);
        let waiting = self.at(Stage::Acquired).chain(self.at(Stage::Offered));
        let mut jobs: Vec<_> = assigned.chain(waiting).map(|(_, job)| job.listed()).collect();
        let counted = self.known.len() - self.at(Stage::Offered).count();
        let missing = self.assigned.saturating_sub(counted);
        jobs.extend((0..missing).map(|index| ForgeJob {
            repository: repository.map(str::to_owned),
            is_assigned: true,
            ..ForgeJob::new(format!("scale-set placeholder {}-{index}", self.assigned))
        }));
        jobs
    }

    /// Which of `names` ran a job to its end.
    pub(super) fn finished(&self, names: &[String]) -> BTreeSet<String> {
        names
            .iter()
            .filter(|name| self.finished.contains(name))
            .cloned()
            .collect()
    }
}

impl Job {
    fn listed(&self) -> ForgeJob {
        let event = &self.event;
        // Swift drops the id with a date that is missing.
        let correlation = JobCorrelation {
            job_id: Some(event.request.0.to_string()),
            enqueued_at: event.queued_at(),
            ..JobCorrelation::default()
        };
        ForgeJob {
            repository: Some(format!("{}/{}", event.owner_name, event.repository_name)),
            correlation: Some(correlation),
            is_assigned: self.stage == Stage::Assigned,
            ..ForgeJob::new(event.job_display_name.clone())
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(kind: &str, request: i64, queue_time: &str, runner: &str) -> JobEvent {
        serde_json::from_value(serde_json::json!({
            "messageType": kind, "runnerRequestId": request, "ownerName": "acme", "repositoryName": "web",
            "jobDisplayName": format!("job-{request}"), "queueTime": queue_time, "runnerName": runner,
        }))
        .unwrap()
    }

    fn jobs(assigned: usize, events: &[(&str, i64, &str)]) -> Jobs {
        let mut jobs = Jobs::default();
        jobs.count(Statistics {
            total_assigned_jobs: assigned,
        });
        for (kind, request, queue_time) in events {
            jobs.note(event(kind, *request, queue_time, ""));
        }
        jobs
    }

    fn names(jobs: &Jobs) -> Vec<(String, bool)> {
        jobs.list(Some("acme/web"))
            .into_iter()
            .map(|job| (job.name, job.is_assigned))
            .collect()
    }

    // GitHubScaleSetListenerTests, the placeholders
    #[test]
    fn githubs_count_decides_how_many_jobs_there_are() {
        let unseen = names(&jobs(2, &[]));
        assert_eq!(unseen[0], ("scale-set placeholder 2-0".to_owned(), true));
        assert_eq!(unseen.len(), 2);

        let known = [("JobAssigned", 1, ""), ("JobStarted", 2, ""), ("JobAvailable", 3, "")];
        let job = |number: i64, is_assigned| (format!("job-{number}"), is_assigned);
        assert_eq!(names(&jobs(2, &known)), [job(1, true), job(2, true), job(3, false)]);
        assert_eq!(
            names(&jobs(1, &known)),
            [job(2, true), job(3, false)],
            "one ended unseen"
        );
        assert_eq!(names(&jobs(3, &known)).len(), 4, "one was never named");
    }

    #[test]
    fn no_more_jobs_are_taken_than_there_are_runners_for() {
        let (early, late) = ("2026-12-24T12:00:00Z", "2026-12-24T12:10:00Z");
        let offers = [
            ("JobAvailable", 1, ""),
            ("JobAvailable", 2, late),
            ("JobAvailable", 3, early),
            ("JobStarted", 9, early),
        ];
        let mut jobs = jobs(1, &offers);
        let takeable = |jobs: &Jobs, slots| jobs.takeable(slots).iter().map(|id| id.0).collect::<Vec<_>>();
        assert_eq!(takeable(&jobs, 0), [0_i64; 0]);
        assert_eq!(takeable(&jobs, 1), [0_i64; 0], "the running job has the runner");
        assert_eq!(takeable(&jobs, 3), [3, 2]);
        assert_eq!(takeable(&jobs, 9), [3, 2, 1]);

        // One went to another scale set.
        jobs.acquired(&[RequestId(3), RequestId(2), RequestId(8)], &[3, 8]);
        assert_eq!(takeable(&jobs, 3), [1], "one runs and one was acquired");
        assert_eq!(
            names(&jobs),
            [
                ("job-9".to_owned(), true),
                ("job-3".to_owned(), false),
                ("job-1".to_owned(), false)
            ]
        );

        // The message with the offer comes again when it was not acknowledged.
        jobs.note(event("JobAvailable", 3, early, ""));
        assert_eq!(takeable(&jobs, 3), [1]);
        jobs.restart();
        assert_eq!(names(&jobs), [("scale-set placeholder 1-0".to_owned(), true)]);
    }

    // GitHubScaleSetListenerTests, the finished runners
    #[test]
    fn the_newest_finished_runners_are_remembered() {
        let mut jobs = jobs(0, &[("JobStarted", 1, "")]);
        jobs.note(event("JobCompleted", 1, "", ""));
        assert_eq!(jobs.list(None), []);
        for number in 0..=512 {
            jobs.note(event("JobCompleted", number, "", &format!("r{number}")));
        }
        let asked = ["r0", "r1", "r512", "other"].map(str::to_owned);
        assert_eq!(jobs.finished(&asked), ["r1", "r512"].map(str::to_owned).into());
    }

    #[test]
    fn a_job_with_a_date_has_its_place_in_the_queue() {
        let jobs = jobs(0, &[("JobAvailable", 5, "2026-12-24T12:00:00Z")]);
        let listed = jobs.list(None);
        let correlation = listed[0].correlation.as_ref().unwrap();
        assert_eq!(correlation.job_id.as_deref(), Some("5"));
        assert!(correlation.enqueued_at.is_some());
        assert_eq!(listed[0].repository.as_deref(), Some("acme/web"));
    }

    #[test]
    fn a_job_without_a_date_keeps_its_id() {
        let listed = jobs(0, &[("JobAvailable", 5, ""), ("JobAvailable", 6, "")]).list(None);
        let correlations = listed.into_iter().map(|job| job.correlation.unwrap());
        let shown: Vec<_> = correlations.map(|it| (it.job_id.unwrap(), it.enqueued_at)).collect();
        assert_eq!(shown, [("5".to_owned(), None), ("6".to_owned(), None)]);
    }
}
