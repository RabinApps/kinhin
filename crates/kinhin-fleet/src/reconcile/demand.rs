//! Asking the forges what waits. `pollDemand` in `FleetReconcile.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::future::Future;
use std::sync::Arc;

use kinhin_domain::{Forge, ForgeError, ForgeJob, RuntimeId, Timestamp};

use super::queue::{Answer, by_repo, merge, planned_date, unassigned, waiting};
use crate::fleet::{Fleet, Forges};
use crate::refusals::Refusals;
use crate::settings::Settings;

/// The jobs of one pass.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Demand {
    /// How many wait.
    pub(super) depth: usize,
    /// How many want a runner, by account and runtime, with their dates.
    pub(super) jobs: BTreeMap<String, BTreeMap<RuntimeId, (i64, Vec<Timestamp>)>>,
    /// How many of those are for each named container pool, by account.
    pub(super) by_pool: BTreeMap<String, BTreeMap<String, (i64, Vec<Timestamp>)>>,
    /// The accounts whose queue could not be read. That is not "no jobs", so nothing is scaled down meanwhile.
    pub(super) failed: BTreeSet<String>,
    /// Where the jobs run that the user wants to run next, in their order.
    pub(super) pins: Vec<RuntimeId>,
}

impl Demand {
    fn new(answers: &[Answer], failed: BTreeSet<String>, settings: &Settings, refusals: &Refusals) -> Self {
        let mut demand = Self {
            depth: answers.iter().map(|answer| unassigned(answer).count()).sum(),
            failed,
            ..Self::default()
        };
        for Answer { account, jobs, .. } in answers.iter().filter(|answer| !answer.is_refused) {
            let by_runtime = demand.jobs.entry(account.clone()).or_default();
            for job in jobs {
                let runtime = settings.runtime_for(job);
                // A job that no pool can take gets no runner: it would only stand idle beside it.
                let Ok(pool) = settings.pool_for(job, runtime) else {
                    continue;
                };
                if !settings.runs(runtime) || refusals.refuse(account, runtime) || refusals.refuse_pool(account, pool) {
                    continue;
                }
                count(by_runtime.entry(runtime).or_default(), job);
                if let Some(pool) = pool {
                    let by_pool = demand.by_pool.entry(account.clone()).or_default();
                    count(by_pool.entry(pool.to_owned()).or_default(), job);
                }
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
        let mut demand = Demand::new(&answers, failed, &self.parts.settings, &self.refusals());
        demand.pins = self.publish_queue(&answers, &demand, is_paused);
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
                    let credentials = forge.map(|forge| forge.credentials());
                    let server =
                        credentials.map(|it| it.instance.clone().unwrap_or_else(|| it.forge.as_str().to_owned()));
                    answers.push(Answer {
                        server: server.unwrap_or_default(),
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
    fn publish_queue(&self, answers: &[Answer], demand: &Demand, is_paused: bool) -> Vec<RuntimeId> {
        if answers.is_empty() {
            return Vec::new();
        }
        let now = self.now.get();
        // An account that did not answer may still have the job of a pin.
        let is_complete = demand.failed.is_empty();
        let settings = &self.parts.settings;
        let jobs = waiting(answers, |job| settings.runtime_for(job));
        self.show_queue_gauges(
            answers
                .iter()
                .map(|answer| (&answer.account, unassigned(answer).count())),
            &jobs,
        );
        let mut pins = self.board.show_queue(jobs, is_complete, |status| {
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
        pins.retain(|runtime| settings.runs(*runtime));
        pins
    }
}
