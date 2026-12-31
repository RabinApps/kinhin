//! A Gitea account for the scenarios, or one that removes its runners after a job, as GitHub.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Mutex, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob,
    ForgeRateLimit, ForgeRegistration, ForgeRunner, GuestJobsForge, HeldJobsForge, InstanceId, JitForge,
    JobAcquisitionForge, JobCorrelation, JobOutcome, ListenerForge, PipelineDetail, PipelineJob, PipelineLog,
    PipelineStep, PushedRunsForge, QueueActionsForge, ResourceUsage, RunnerProcess, RuntimeId, Secret,
};
use kinhin_testkit::control::{Control, FakeError};
use kinhin_testkit::forge::{FakeForge, ForgeOperation};

use crate::capabilities::Capabilities;
use crate::connection::ScaleSet;

/// The script that asks an instance for its runner.
pub const ASK: &str = "how is the runner";

#[derive(Default)]
struct State {
    runners: Vec<ForgeRunner>,
    last_id: u64,
    queue: Vec<ForgeJob>,
    running: Vec<ForgeJob>,
    has_no_list: bool,
    panics: bool,
    rate_limit: Option<ForgeRateLimit>,
    retires: BTreeSet<String>,
    hides_activity: bool,
    /// What was done with the waiting jobs.
    actions: Vec<&'static str>,
    /// How the runners are, as each instance says; `None` for no answer.
    process: Option<RunnerProcess>,
    /// What the fleet said about its runs.
    told: Vec<String>,
}

impl State {
    /// Lists `name` like this. A runner that is there already keeps its id.
    fn set_runner(&mut self, name: &str, online: bool, busy: bool) {
        self.last_id += 1;
        let old = self.runners.iter().position(|runner| runner.name == name);
        let id = old.map_or(self.last_id.to_string(), |index| self.runners.remove(index).id);
        self.runners.push(ForgeRunner {
            online,
            ..ForgeRunner::online(id, name, busy)
        });
    }
}

/// The testkit's forge under an account's name, with its own runners and jobs.
pub struct TestForge {
    account: AccountName,
    fake: FakeForge,
    state: Mutex<State>,
    /// Whether waiting jobs can be queued again and skipped.
    pub has_queue_actions: AtomicBool,
    /// Jobs that finished a while ago can be listed.
    pub has_history: AtomicBool,
    /// A runner leaves the list after its job.
    pub deregisters: AtomicBool,
    /// How many seconds it searches for finished runners, with requests that count. 0: it knows them.
    pub search_seconds: AtomicU64,
    /// How often it was asked for finished runners.
    pub searches: AtomicUsize,
    /// Each runner is made with a token of its own, as on GitLab, and no other token exists.
    pub makes_runners: AtomicBool,
    /// The server says that its scope has many repositories.
    pub covers_many: AtomicBool,
    /// The server says that it does not hold a runner to one job when it is asked next.
    pub is_downgraded: AtomicBool,
    /// What only some forges can do.
    pub can: Capabilities,
    /// It hands out its jobs, as GitHub does with scale sets.
    pub is_scale_set: AtomicBool,
    pub scale_set: ScaleSet,
    /// Each job comes with the config of its runner, as from Kinhin Relay.
    pub pushes_runs: AtomicBool,
    /// Its jobs went back when the fleet asks for one.
    pub refuses_claims: AtomicBool,
    /// It cannot be told about a pause.
    pub refuses_pause: AtomicBool,
}

impl TestForge {
    pub fn new(account: &str, scope: &str) -> Self {
        Self {
            account: AccountName::new(account).unwrap(),
            fake: FakeForge::gitea().with_scope(scope),
            state: Mutex::new(State {
                process: Some(RunnerProcess::Running),
                ..State::default()
            }),
            has_queue_actions: AtomicBool::new(false),
            has_history: AtomicBool::new(true),
            deregisters: AtomicBool::new(false),
            search_seconds: AtomicU64::new(0),
            searches: AtomicUsize::new(0),
            makes_runners: AtomicBool::new(false),
            covers_many: AtomicBool::new(false),
            is_downgraded: AtomicBool::new(false),
            can: Capabilities::default(),
            is_scale_set: AtomicBool::new(false),
            scale_set: ScaleSet::new(account),
            pushes_runs: AtomicBool::new(false),
            refuses_claims: AtomicBool::new(false),
            refuses_pause: AtomicBool::new(false),
        }
    }

    fn change<T>(&self, change: impl FnOnce(&mut State) -> T) -> T {
        change(&mut self.state.lock().unwrap_or_else(PoisonError::into_inner))
    }

    /// The testkit's forge behind it.
    pub const fn fake(&self) -> &FakeForge {
        &self.fake
    }

    pub fn queue_actions_done(&self) -> Vec<&'static str> {
        self.change(|state| state.actions.clone())
    }

    pub const fn control(&self) -> &Control<ForgeOperation, ForgeError> {
        self.fake.control()
    }

    /// This many jobs wait, with the ids `0`, `1` and so on.
    pub fn queue(&self, count: usize) {
        let names: Vec<_> = (0..count).map(|index| format!("job {index}")).collect();
        self.queue_named(&names.iter().map(String::as_str).collect::<Vec<_>>());
    }

    /// One job for each of these labels waits. One that asks for several has them in one text, with spaces.
    pub fn queue_labeled(&self, labels: &[&str]) {
        let job = |(index, labels): (usize, &&str)| ForgeJob {
            labels: Some(labels.split_whitespace().map(str::to_owned).collect()),
            ..self.job(index, &format!("job {index}"))
        };
        // At once: a pass that saw them without labels would start something else.
        self.change(|state| state.queue = labels.iter().enumerate().map(job).collect());
    }

    /// These jobs wait.
    pub fn queue_jobs(&self, jobs: Vec<ForgeJob>) {
        self.change(|state| state.queue = jobs);
    }

    pub fn set_project_file(&self, version: &str, text: &str) {
        let key = format!("{}@{version}", self.fake.scope());
        self.fake.set_project_file(key, text);
    }

    /// The versions whose file was asked for.
    pub fn read_files(&self) -> Vec<String> {
        let files = self.control().subjects(ForgeOperation::ProjectFile);
        let version = |file: &String| file.rsplit_once('@').unwrap().1.to_owned();
        files.iter().map(version).collect()
    }

    /// Jobs with these names wait, with the ids `0`, `1` and so on.
    pub fn queue_named(&self, names: &[&str]) {
        let job = |(index, name): (usize, &&str)| self.job(index, name);
        self.change(|state| state.queue = names.iter().enumerate().map(job).collect());
    }

    fn job(&self, index: usize, name: &str) -> ForgeJob {
        ForgeJob {
            repository: Some(self.fake.scope().to_owned()),
            correlation: Some(JobCorrelation {
                job_id: Some(index.to_string()),
                ..JobCorrelation::default()
            }),
            ..ForgeJob::new(name)
        }
    }

    /// The forge gives the first jobs, this many, to the fleet. They are listed until they are done.
    pub fn assign(&self, count: usize) {
        self.queue(count);
        self.change(|state| state.queue.iter_mut().for_each(|job| job.is_assigned = true));
        self.scale_set.wake();
    }

    /// The server sends these runs.
    pub fn push(&self, routes: &[&str]) {
        self.queue_named(routes);
        self.scale_set.wake();
    }

    /// Each instance says this about its runner from now on; `None` for nothing that can be understood.
    pub fn set_process(&self, process: Option<RunnerProcess>) {
        self.change(|state| state.process = process);
    }

    /// What the fleet said about its runs and about a pause. What an instance uses is there once.
    pub fn told(&self) -> Vec<String> {
        self.change(|state| state.told.clone())
    }

    /// The run of `runner`. A forge that got it from nobody has none.
    fn route_of(&self, runner: &str) -> Option<String> {
        self.change(|state| {
            let mut jobs = state.queue.iter();
            let job = jobs.find(|job| job.runner_name.as_deref() == Some(runner));
            job.map(|job| job.name.clone())
        })
    }

    /// The first waiting job has this id.
    pub fn rename_first(&self, id: &str) {
        self.describe_first(JobCorrelation {
            job_id: Some(id.to_owned()),
            ..JobCorrelation::default()
        });
    }

    /// The forge says this about the first waiting job.
    pub fn describe_first(&self, job: JobCorrelation) {
        self.change(|state| state.queue[0].correlation = Some(job));
    }

    pub fn set_runner(&self, name: &str, online: bool, busy: bool) {
        self.change(|state| state.set_runner(name, online, busy));
    }

    /// The first waiting job goes to `runner`.
    pub fn take_job(&self, runner: &str) {
        self.change(|state| {
            state.set_runner(runner, true, true);
            let mut job = state.queue.remove(0);
            job.runner_name = Some(runner.to_owned());
            state.running.push(job);
        });
    }

    /// A new job goes to `runner` before anyone sees it wait.
    pub fn start_job(&self, runner: &str) {
        let job = ForgeJob {
            runner_name: Some(runner.to_owned()),
            ..ForgeJob::new("quick")
        };
        self.change(|state| {
            state.set_runner(runner, true, true);
            state.running.push(job);
        });
    }

    /// The job of `runner` ends. The server removes a runner for one job.
    pub fn finish_job(&self, runner: &str, is_one_job: bool) {
        self.change(|state| {
            state.running.retain(|job| job.runner_name.as_deref() != Some(runner));
            if is_one_job {
                state.runners.retain(|known| known.name != runner);
            } else {
                state.set_runner(runner, true, false);
            }
        });
    }

    pub fn remove_runner(&self, name: &str) {
        self.change(|state| state.runners.retain(|runner| runner.name != name));
    }

    pub fn runner_names(&self) -> Vec<String> {
        self.change(|state| state.runners.iter().map(|runner| runner.name.clone()).collect())
    }

    /// The server has no runner list, as Forgejo before 15.
    pub fn hide_runners(&self) {
        self.change(|state| state.has_no_list = true);
    }

    /// The server does not say whether anything runs.
    pub fn hide_activity(&self, hides: bool) {
        self.change(|state| state.hides_activity = hides);
    }

    pub fn panic_on_queue(&self, panics: bool) {
        self.change(|state| state.panics = panics);
    }

    pub fn set_rate_limit(&self, limit: ForgeRateLimit) {
        self.change(|state| state.rate_limit = Some(limit));
    }

    /// The runner of this name is taken away when the engine asks for the ones that are done.
    pub fn retire(&self, name: &str) {
        self.change(|state| state.retires.insert(name.to_owned()));
    }
}

#[async_trait]
impl Forge for TestForge {
    fn id(&self) -> ForgeId {
        self.fake.id()
    }

    fn name(&self) -> String {
        "Gitea".to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        self.fake.credentials()
    }

    fn account(&self) -> AccountName {
        self.account.clone()
    }

    fn labels(&self) -> Vec<String> {
        self.fake.labels()
    }

    fn registration(&self) -> ForgeRegistration {
        if self.jit().is_some() || self.pushed_runs().is_some() {
            ForgeRegistration::JitConfig
        } else if self.makes_runners.load(Ordering::SeqCst) {
            ForgeRegistration::PerRunner
        } else {
            self.fake.registration()
        }
    }

    fn covers_many_repositories(&self) -> bool {
        self.covers_many.load(std::sync::atomic::Ordering::SeqCst)
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        if self.deregisters.load(Ordering::SeqCst) {
            ForgeExitSemantics::Deregisters
        } else {
            self.fake.exit_semantics()
        }
    }

    fn removes_one_job_runners(&self) -> bool {
        !self.deregisters.load(Ordering::SeqCst)
    }

    fn runners_limited_to_one_job(&self) -> Option<bool> {
        self.fake.runners_limited_to_one_job()
    }

    fn one_job_depends_on_release(&self) -> bool {
        !self.deregisters.load(Ordering::SeqCst)
    }

    async fn read_one_job_support(&self) {
        if self.is_downgraded.load(Ordering::SeqCst) {
            self.fake.set_limited_to_one_job(Some(false));
        }
    }

    fn mark_runners_not_limited_to_one_job(&self) {
        self.fake.mark_runners_not_limited_to_one_job();
    }

    fn registration_url(&self) -> String {
        format!("https://{}.example.com", self.account)
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        self.fake.mint_registration_token().await
    }

    async fn registration_tokens(
        &self,
        runner_names: &[String],
        labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        self.fake.mint_registration_token().await?;
        let token = |name: &String| {
            self.set_runner(name, false, false);
            (name.clone(), Secret::new(format!("own-{name}-{}", labels.join("+"))))
        };
        Ok(runner_names.iter().map(token).collect())
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.fake.runners().await?;
        Ok(self.change(|state| {
            if state.has_no_list {
                Vec::new()
            } else {
                state.runners.clone()
            }
        }))
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        self.searches.fetch_add(1, Ordering::SeqCst);
        tokio::time::sleep(Duration::from_secs(self.search_seconds.load(Ordering::SeqCst))).await;
        self.fake.runners_reported_finished(names).await
    }

    fn finished_lookup_costs_requests(&self) -> bool {
        self.search_seconds.load(Ordering::SeqCst) > 0
    }

    async fn unlisted_runner_activity(&self, _fresh: bool) -> Result<Option<usize>, ForgeError> {
        if self.change(|state| state.hides_activity) {
            return Err(FakeError::new("no activity").into());
        }
        Ok(self.change(|state| state.has_no_list.then_some(state.running.len())))
    }

    async fn retire_single_job_runners(&self, runners: &[ForgeRunner]) -> BTreeSet<String> {
        let retired = self.change(|state| state.retires.clone());
        let done = runners.iter().filter(|runner| retired.contains(&runner.name));
        let ids = done.clone().map(|runner| runner.id.clone()).collect();
        done.for_each(|runner| {
            self.fake.report_finished(&runner.name);
            self.remove_runner(&runner.name);
        });
        ids
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        self.fake.delete_runner(id).await?;
        self.change(|state| state.runners.retain(|runner| runner.id != id));
        Ok(())
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        self.fake.queued_jobs().await?;
        let (panics, queue) = self.change(|state| (state.panics, state.queue.clone()));
        assert!(!panics, "the forge panics");
        Ok(queue)
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        self.fake.running_jobs().await?;
        Ok(self.change(|state| state.running.clone()))
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        self.fake.project_file(repository, git_ref).await
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.change(|state| state.rate_limit)
    }

    async fn pipeline_detail(
        &self,
        runner_name: &str,
        repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        self.fake.pipeline_detail(runner_name, repository).await
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        self.fake.job_outcome(job).await
    }

    async fn job_outcome_of_instance(&self, instance: &InstanceId) -> Result<Option<JobOutcome>, ForgeError> {
        self.fake.job_outcome_of_instance(instance).await
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        let has_history = self.has_history.load(Ordering::SeqCst);
        self.fake.history().filter(|_| has_history)
    }

    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        self.fake.pipeline_log(job, step).await
    }

    fn queue_actions(&self) -> Option<&dyn QueueActionsForge> {
        self.has_queue_actions.load(Ordering::SeqCst).then_some(self)
    }

    fn refuses_to_remove_busy_runners(&self) -> bool {
        self.can.refuse_removal.load(Ordering::SeqCst)
    }

    fn job_acquisition(&self) -> Option<&dyn JobAcquisitionForge> {
        let is_on = self.can.acquire_jobs.load(Ordering::SeqCst);
        is_on.then_some(&self.can)
    }

    fn jit(&self) -> Option<&dyn JitForge> {
        self.is_scale_set.load(Ordering::SeqCst).then_some(&self.scale_set)
    }

    fn listener(&self) -> Option<&dyn ListenerForge> {
        let listens = self.is_scale_set.load(Ordering::SeqCst) || self.pushes_runs.load(Ordering::SeqCst);
        listens.then_some(&self.scale_set)
    }

    fn pushed_runs(&self) -> Option<&dyn PushedRunsForge> {
        self.pushes_runs.load(Ordering::SeqCst).then_some(self)
    }

    fn guest_jobs(&self) -> Option<&dyn GuestJobsForge> {
        let is_on = self.can.read_guests.load(Ordering::SeqCst);
        is_on.then_some(&self.can)
    }

    fn held_jobs(&self) -> Option<&dyn HeldJobsForge> {
        let is_on = self.can.hold_jobs.load(Ordering::SeqCst);
        is_on.then_some(&self.can)
    }
}

#[async_trait]
impl PushedRunsForge for TestForge {
    fn claim_run(&self, runner: &str, _runtime: RuntimeId) -> Option<Secret<String>> {
        if self.refuses_claims.load(Ordering::SeqCst) {
            return None;
        }
        let route = self.route_of(runner).or_else(|| {
            self.change(|state| {
                let job = state.queue.iter_mut().find(|job| job.runner_name.is_none())?;
                job.runner_name = Some(runner.to_owned());
                job.is_assigned = true;
                Some(job.name.clone())
            })
        });
        route.map(|route| Secret::new(format!("config-of-{route}-0123456789")))
    }

    fn run_started(&self, runner: &str, cpus: u32, memory_mb: u32) {
        if let Some(route) = self.route_of(runner) {
            self.change(|state| state.told.push(format!("started {route} {cpus}/{memory_mb}")));
        }
    }

    fn run_uses(&self, runner: &str, _usage: &ResourceUsage) {
        if let Some(route) = self.route_of(runner) {
            let text = format!("used {route}");
            self.change(|state| {
                if !state.told.contains(&text) {
                    state.told.push(text);
                }
            });
        }
    }

    fn run_ended(&self, runner: &str, succeeded: bool, message: Option<String>) {
        if let Some(route) = self.route_of(runner) {
            let text = if succeeded {
                format!("ended {route}")
            } else {
                format!("failed {route}: {}", message.unwrap_or_default())
            };
            self.change(|state| {
                state.told.push(text);
                state.queue.retain(|job| job.runner_name.as_deref() != Some(runner));
            });
        }
    }

    fn runner_process_script(&self) -> String {
        ASK.to_owned()
    }

    fn runner_process_from_output(&self, _output: &str) -> Option<RunnerProcess> {
        self.change(|state| state.process)
    }

    async fn set_paused(&self, is_paused: bool) -> Result<(), ForgeError> {
        if self.refuses_pause.load(Ordering::SeqCst) {
            return Err(FakeError::new("no pause").into());
        }
        let text = if is_paused { "paused" } else { "resumed" };
        self.change(|state| state.told.push(text.to_owned()));
        Ok(())
    }
}

/// The first of each succeeds, the second fails.
#[async_trait]
impl QueueActionsForge for TestForge {
    async fn requeue_queued_jobs(&self) -> Result<(), ForgeError> {
        self.act("requeue")
    }

    async fn skip_queued_jobs(&self) -> Result<(), ForgeError> {
        self.act("skip")
    }
}

impl TestForge {
    fn act(&self, action: &'static str) -> Result<(), ForgeError> {
        self.change(|state| {
            if state.actions.contains(&action) {
                return Err(FakeError::new("the forge is busy").into());
            }
            state.actions.push(action);
            Ok(())
        })
    }
}
