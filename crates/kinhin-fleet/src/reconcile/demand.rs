//! Asking the forges what waits. `pollDemand` in `FleetReconcile.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::future::Future;
use std::sync::Arc;

use kinhin_domain::{Forge, ForgeError, ForgeJob, RuntimeId, Timestamp, ToolchainsConfig};
use kinhin_images::{CacheOwner, ProjectBake};
use kinhin_plan::scale::{IdleKey, Pins as PlannedPins, SizedJob};
use tokio_util::sync::CancellationToken;

use super::general::no_target;
use super::queue::{Answer, Place, by_repo, enqueued_at, merge, planned_date, queue_key, unassigned, waiting};
use crate::fleet::{Fleet, Forges};
use crate::pins::Pins;
use crate::project_files::FileKey;
use crate::project_images::{Order, Orders};
use crate::refusals::Refusals;
use crate::settings::{Settings, no_runner};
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
    /// The ones that ask for their own size, which are in no count but `depth`.
    pub(super) sized: Vec<SizedJob>,
    /// Why some of them can run nowhere.
    pub(super) unservable: BTreeSet<String>,
    /// Where the jobs run that the user wants to run next, in their order.
    pub(super) pins: PlannedPins,
}

/// Where each job runs, with what the user pinned before this pass.
struct Places<'a> {
    settings: &'a Settings,
    pins: Pins,
    /// The keys of the jobs that ask for a general name which no target can serve.
    nowhere: BTreeSet<String>,
    /// The image for its project that each job gets, by its key.
    projects: BTreeMap<String, String>,
}

impl Places<'_> {
    /// Where `job` of `account` is going to run, or why it cannot. Of a label that no pool has nothing is said, since the
    /// forge alone may know it, except for a pinned job that would get a VM.
    fn of(&self, account: &str, job: &ForgeJob) -> Place {
        let pools = &self.settings.pools;
        let nowhere = |runtime, why| Place {
            runtime,
            image: None,
            unservable: Some(why),
            size: None,
        };
        let asked = job.labels.as_deref().unwrap_or_default();
        if self.nowhere.contains(&queue_key(account, job)) {
            return nowhere(pools.default().runtime, no_target(asked));
        }
        let runtime = match self.settings.runtime_for(account, job) {
            Ok(runtime) => runtime,
            Err(why) => return nowhere(pools.default().runtime, why),
        };
        let Some(key) = self.settings.key_for(job, runtime) else {
            return nowhere(runtime, no_runner(asked));
        };
        let size = match self.settings.size_for(job, &key) {
            Ok(size) => size,
            Err(why) => return nowhere(runtime, why),
        };
        let is_vm = runtime == RuntimeId::Tart;
        let is_checked = is_vm && !job.is_assigned && self.pins.has(&queue_key(account, job));
        if let Some(why) = is_checked.then(|| pools.unservable(asked)).flatten() {
            return nowhere(runtime, why);
        }
        let image = pools.image_for(asked).filter(|_| is_vm);
        let project = self.project_image(account, job).filter(|_| is_vm);
        Place {
            runtime,
            image: project.cloned().or_else(|| image.map(|pool| pool.image.clone())),
            unservable: None,
            size,
        }
    }

    fn project_image(&self, account: &str, job: &ForgeJob) -> Option<&String> {
        self.projects.get(&queue_key(account, job))
    }

    /// What the plan needs to know about `jobs`, which are pinned: where each runs that can.
    fn planned(&self, jobs: Vec<QueuedJob>) -> PlannedPins {
        let mut pins = PlannedPins::default();
        for job in jobs {
            // One with a size of its own goes first by itself.
            if job.unservable.is_some() || job.resources.is_some() || !self.settings.runs(job.pool) {
                continue;
            }
            pins.runtimes.push(job.pool);
            let pools = &self.settings.pools;
            let name = |image: String| match pools.project_image(Some(&image)) {
                Some(_) => image,
                None => pools
                    .of(job.pool, Some(&image))
                    .vm_name()
                    .unwrap_or_default()
                    .to_owned(),
            };
            pins.images.extend(job.image.map(name));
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
                if let Some(why) = place.unservable {
                    // It gets no runner, which would only stand idle beside it.
                    demand.unservable.insert(match job.resources {
                        Some(_) => format!("{} cannot run: {why}", job.name),
                        None => why,
                    });
                    continue;
                }
                let project = places.project_image(account, job).map(IdleKey::image);
                let key = project.or_else(|| settings.key_for(job, runtime));
                let is_open = |key: &IdleKey| {
                    // An image for a project is a clone of another.
                    let name = settings.pools.of(runtime, key.name()).name.as_deref();
                    settings.runs(runtime) && !refusals.refuse_in(account, runtime, name)
                };
                let Some(key) = key.filter(is_open) else {
                    continue;
                };
                if let Some(size) = place.size {
                    demand.sized.push(SizedJob {
                        account: account.clone(),
                        key,
                        size,
                        enqueued_at: enqueued_at(job),
                        pin: places.pins.position(&queue_key(account, job)),
                    });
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
    pub(super) async fn poll_demand(self: &Arc<Self>, is_paused: bool, run: &CancellationToken) -> Demand {
        let forges = self.forges();
        if is_paused && !self.parts.settings.auto_resume {
            self.clear_attribution();
            self.find_project_images(&Orders::default(), run).await;
            return Demand::default();
        }
        let (mut answers, failed) = self.read_queues(&forges).await;
        let nowhere = self.place_general_jobs(&mut answers);
        let orders = if is_paused {
            Orders::default()
        } else {
            self.orders(&forges, &answers).await
        };
        let projects = self.find_project_images(&orders, run).await;
        let places = Places {
            settings: &self.parts.settings,
            pins: self.board.pins(),
            nowhere,
            projects,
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

    /// The images that the jobs in `answers` need for their projects. What the file of a repository asks for counts more than
    /// the `toolchains:` of its project.
    async fn orders(&self, forges: &Forges, answers: &[Answer]) -> Orders {
        let settings = &self.parts.settings;
        let served = answers.iter().filter(|answer| !answer.is_refused);
        let jobs = served.flat_map(|answer| answer.jobs.iter().map(move |job| (answer, job)));
        let jobs = jobs.filter_map(|(answer, job)| Some((answer, job, settings.project_of(&answer.account, job)?)));
        let jobs: Vec<_> = jobs
            .map(|(answer, job, (repository, project, base))| {
                let file = project.repo_file.then(|| FileKey::of(&answer.account, repository, job));
                // Whoever is not trusted must not write into a cache that others read.
                let has_cache = project.share_cache && !job.is_untrusted();
                let cache = has_cache.then(|| CacheOwner::new(&answer.server, repository));
                let bake = move |toolchains: &ToolchainsConfig| ProjectBake {
                    base: base.to_owned(),
                    toolchains: toolchains.clone(),
                    cache,
                };
                (queue_key(&answer.account, job), repository, project, bake, file)
            })
            .collect();
        let wanted = jobs.iter().filter_map(|(_, _, _, _, file)| file.clone()).collect();
        let files = self.project_files(forges, wanted).await;
        let mut orders = Orders::default();
        for (job, repository, project, bake, file) in jobs {
            let file = file.and_then(|key| files.get(&key));
            orders.problems.extend(file.and_then(|file| file.problem.clone()));
            let asked = file.and_then(|file| file.toolchains.as_ref());
            if let Some(toolchains) = asked.or(project.toolchains.as_ref()) {
                orders.images.push(Order {
                    job,
                    repository: repository.to_owned(),
                    bake: bake(toolchains),
                });
            }
        }
        orders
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
                Ok(mut jobs) => {
                    if self.parts.settings.sizing.is_some() {
                        jobs.iter_mut().for_each(ForgeJob::read_resources);
                    }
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
