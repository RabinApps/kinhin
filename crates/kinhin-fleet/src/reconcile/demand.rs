//! Asking the forges what waits. `pollDemand` in `FleetReconcile.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::future::Future;
use std::sync::Arc;

use kinhin_domain::{Forge, ForgeError, ForgeJob, RuntimeId, Timestamp};
use kinhin_plan::scale::{IdleKey, Pins as PlannedPins};

use super::queue::{Answer, Place, by_repo, merge, planned_date, queue_key, unassigned, waiting};
use crate::fleet::{Fleet, Forges};
use crate::pins::Pins;
use crate::refusals::Refusals;
use crate::settings::Settings;
use crate::status::QueuedJob;

/// The jobs of one pass.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Demand {
    /// How many wait.
    pub(super) depth: usize,
    /// How many want a runner, by account and runtime, with their dates.
    pub(super) jobs: BTreeMap<String, BTreeMap<RuntimeId, (i64, Vec<Timestamp>)>>,
    /// The same by account and container pool or image.
    pub(super) by_pool: BTreeMap<String, BTreeMap<IdleKey, (i64, Vec<Timestamp>)>>,
    /// The accounts whose queue could not be read. That is not "no jobs", so nothing is scaled down meanwhile.
    pub(super) failed: BTreeSet<String>,
    /// Where the jobs run that the user wants to run next, in their order.
    pub(super) pins: PlannedPins,
}

/// Where each job runs, with what the user pinned before this pass.
struct Places<'a> {
    settings: &'a Settings,
    pins: Pins,
}

impl Places<'_> {
    /// Where `job` of `account` is going to run. Why no VM can run a job is only said, and only counts, for a pinned one: any
    /// other counts for the default image, as one that asks for a label which only the forge knows.
    fn of(&self, account: &str, job: &ForgeJob) -> Place {
        let runtime = self.settings.runtime_for(job);
        let asked = job.labels.as_deref().unwrap_or_default();
        let is_vm = runtime == RuntimeId::Tart;
        let is_checked = is_vm && !job.is_assigned && self.pins.has(&queue_key(account, job));
        let pools = &self.settings.pools;
        let unservable = is_checked.then(|| pools.unservable(asked)).flatten();
        let image = pools.image_for(asked).filter(|_| is_vm && unservable.is_none());
        Place {
            runtime,
            image: image.map(|pool| pool.image.clone()),
            unservable,
        }
    }

    /// What the plan needs to know about `jobs`, which are pinned: where each runs that can.
    fn planned(&self, jobs: Vec<QueuedJob>) -> PlannedPins {
        let mut pins = PlannedPins::default();
        for job in jobs {
            if job.unservable.is_some() || !self.settings.runs(job.pool) {
                continue;
            }
            pins.runtimes.push(job.pool);
            let pool = job.image.map(|image| self.settings.pools.of(job.pool, Some(&image)));
            pins.images
                .extend(pool.map(|pool| pool.vm_name().unwrap_or_default().to_owned()));
        }
        pins
    }
}

impl Demand {
    fn new(answers: &[Answer], failed: BTreeSet<String>, places: &Places<'_>, refusals: &Refusals) -> Self {
        let settings = places.settings;
        let mut demand = Self {
            depth: answers.iter().map(|answer| unassigned(answer).count()).sum(),
            failed,
            ..Self::default()
        };
        for Answer { account, jobs, .. } in answers.iter().filter(|answer| !answer.is_refused) {
            let by_runtime = demand.jobs.entry(account.clone()).or_default();
            for job in jobs {
                let place = places.of(account, job);
                let runtime = place.runtime;
                // A job that no pool can take gets no runner: it would only stand idle beside it.
                let key = settings.key_for(job, runtime).filter(|_| place.unservable.is_none());
                let Some(key) = key.filter(|_| settings.runs(runtime) && !refusals.refuse(account, runtime)) else {
                    continue;
                };
                let container = key.name().filter(|_| runtime == RuntimeId::AppleContainer);
                if refusals.refuse_pool(account, container) {
                    continue;
                }
                count(by_runtime.entry(runtime).or_default(), job);
                let by_pool = demand.by_pool.entry(account.clone()).or_default();
                count(by_pool.entry(key).or_default(), job);
            }
        }
        demand
    }
}

fn count((jobs, dates): &mut (i64, Vec<Timestamp>), job: &ForgeJob) {
    *jobs += 1;
    dates.extend(planned_date(job));
}

impl Fleet {
    /// What the forges ask for now. During a pause that is nothing, whatever waits.
    pub(super) async fn poll_demand(self: &Arc<Self>, is_paused: bool) -> Demand {
        let forges = self.forges();
        if is_paused && !self.parts.settings.auto_resume {
            self.clear_attribution();
            return Demand::default();
        }
        let (answers, failed) = self.read_queues(&forges).await;
        let places = Places {
            settings: &self.parts.settings,
            pins: self.board.pins(),
        };
        let mut demand = Demand::new(&answers, failed, &places, &self.refusals());
        demand.pins = self.publish_queue(&answers, &demand, &places, is_paused);
        if is_paused {
            // Nobody answering is not an empty queue.
            if demand.depth == 0 && !answers.is_empty() {
                self.info("engine", "auto-resume: queue is empty while paused");
                self.board.change(|status| status.paused = false);
            }
            if self.has_jobs() {
                self.attribute(&forges).await;
            }
            return Demand::default();
        }
        self.attribute(&forges).await;
        demand
    }

    /// Asks every forge the same, a few at a time. The answers are in the order of the accounts.
    pub(crate) async fn ask<T, F>(
        &self,
        forges: &Forges,
        question: impl Fn(Arc<dyn Forge>) -> F,
    ) -> Vec<(String, Result<T, String>)>
    where
        T: Send + 'static,
        F: Future<Output = Result<T, ForgeError>> + Send + 'static,
    {
        let calls: Vec<_> = forges
            .iter()
            .map(|(account, forge)| {
                let (turns, call) = (Arc::clone(&self.forge_reads), question(Arc::clone(forge)));
                let call = async move {
                    // Nobody closes the semaphore.
                    let _turn = turns.acquire().await;
                    call.await
                };
                (account.clone(), self.tasks.spawn(call))
            })
            .collect();
        let mut answers = Vec::new();
        for (account, call) in calls {
            let answer = match call.await {
                Ok(answer) => answer.map_err(|error| error.to_string()),
                Err(panic) => Err(panic.to_string()),
            };
            answers.push((account, answer));
        }
        answers
    }

    async fn read_queues(&self, forges: &Forges) -> (Vec<Answer>, BTreeSet<String>) {
        let mut answers = Vec::new();
        let mut failed = BTreeSet::new();
        let read = self.ask(forges, |forge| async move { forge.queued_jobs().await }).await;
        let refusals = self.refusals();
        for (account, answer) in read {
            let source = format!("queue:{account}");
            match answer {
                Ok(jobs) => {
                    self.board.alert(&source, None);
                    let forge = forges.get(&account);
                    let server = forge.map(|forge| forge.credentials().server());
                    answers.push(Answer {
                        server: server.unwrap_or_default().to_owned(),
                        is_refused: refusals.refuse_all_of(&account),
                        attributes_by_repo: forge.is_some_and(|forge| forge.attributes_by_repo()),
                        jobs,
                        account,
                    });
                }
                Err(problem) => {
                    self.warn(
                        "engine",
                        &format!("could not fetch the queue of account '{account}': {problem}"),
                    );
                    self.count_unread_queue(&problem);
                    self.board.alert(&source, Some(problem));
                    failed.insert(account);
                }
            }
        }
        (merge(answers), failed)
    }

    /// Shows the queue. When no forge answered the last one stays, with its date: an empty one would look healthy.
    /// Returns where the pinned jobs run.
    fn publish_queue(&self, answers: &[Answer], demand: &Demand, places: &Places<'_>, is_paused: bool) -> PlannedPins {
        if answers.is_empty() {
            return PlannedPins::default();
        }
        let now = self.now.get();
        // An account that did not answer may still have the job of a pin.
        let is_complete = demand.failed.is_empty();
        let jobs = waiting(answers, |account, job| places.of(account, job));
        self.show_queue_gauges(
            answers
                .iter()
                .map(|answer| (&answer.account, unassigned(answer).count())),
            &jobs,
        );
        let pinned = self.board.show_queue(jobs, is_complete, |status| {
            status.queue_polled_at = Some(now);
            status.queue_by_forge = answers
                .iter()
                .map(|answer| (answer.account.clone(), unassigned(answer).count()))
                .collect();
            if !is_paused {
                status.queue_depth = demand.depth;
                status.queue_by_repo = by_repo(answers);
            }
        });
        places.planned(pinned)
    }
}
