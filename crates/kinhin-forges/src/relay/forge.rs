//! The forge of a Kinhin Relay account. `RelayForge.swift`.
//!
//! Jobs come from the connection and nowhere else, each with the config of its runner, which GitHub made for it. Relay has
//! no list of runners, so the ones here are those that the fleet says it started.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::{runner_process_from_output, runner_process_script};
use kinhin_domain::{
    AccountName, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob, ForgeListener,
    ForgeRegistration, ForgeRunner, JobCorrelation, JobOutcome, JobResult, ListenerForge, PushedRunsForge,
    ResourceUsage, RunnerProcess, RuntimeId, Secret,
};

use super::error::RelayError;
use super::listener::{RelayListener, RelaySettings, SaveToken};
use super::machine::RelayMachine;
use super::pools::FleetFacts;
use super::runs::Placed;
use super::server::RelayCredentials;
use crate::ForgeHttp;

/// How often the machine tells Relay how it is.
const BEAT: Duration = Duration::from_secs(25);
/// How long a job may wait for an instance.
const CLAIM_LIMIT: Duration = Duration::from_mins(10);

type Wake = Arc<dyn Fn() + Send + Sync>;

/// What the fleet gives a Relay account.
pub struct RelayForgeSettings {
    /// The account.
    pub account: AccountName,
    /// The version of this kinhin.
    pub version: String,
    /// The pools of the fleet. The room in each is what [`ListenerForge::offer`] says once it was called.
    pub facts: Arc<dyn Fn() -> FleetFacts + Send + Sync>,
    /// Where a new token goes.
    pub save_token: SaveToken,
}

/// An account whose jobs Kinhin Relay sends.
pub struct RelayForge {
    account: AccountName,
    credentials: ForgeCredentials,
    http: ForgeHttp,
    listener: Arc<RelayListener>,
    shared: Arc<Shared>,
}

/// What the listener reads while it runs. Both locks are leaves, held to copy or replace the value.
#[derive(Default)]
struct Shared {
    /// How many jobs each runtime can have now. `None` until the fleet has said so.
    room: Mutex<Option<BTreeMap<RuntimeId, usize>>>,
    wake: Mutex<Option<Wake>>,
}

impl Shared {
    fn limit(&self, mut facts: FleetFacts) -> FleetFacts {
        if let Some(room) = &*self.room.lock().unwrap_or_else(PoisonError::into_inner) {
            for (runtime, pool) in &mut facts.pools {
                pool.room = room.get(runtime).copied().unwrap_or(0);
            }
        }
        facts
    }

    fn wake(&self) {
        let wake = self.wake.lock().unwrap_or_else(PoisonError::into_inner).clone();
        if let Some(wake) = wake {
            wake();
        }
    }
}

impl RelayForge {
    /// Asks the server whether it knows the machine and its token. It listens for jobs once its listener is started.
    ///
    /// # Errors
    /// When the server does not accept the token or does not answer.
    pub async fn connect(
        http: ForgeHttp,
        credentials: RelayCredentials,
        settings: RelayForgeSettings,
    ) -> Result<Self, RelayError> {
        RelayMachine::new(http.clone(), credentials.clone()).check().await?;
        let shared = Arc::<Shared>::default();
        let (limits, wakes) = (Arc::clone(&shared), Arc::clone(&shared));
        let facts = settings.facts;
        let forge = ForgeCredentials {
            forge: ForgeId::KinhinRelay,
            token: credentials.token.clone(),
            scope: credentials.machine_id.clone(),
            instance: Some(credentials.server.origin().to_owned()),
        };
        let listening = RelaySettings {
            account: settings.account.to_string(),
            credentials,
            version: settings.version,
            beat: BEAT,
            claim_limit: CLAIM_LIMIT,
            facts: Arc::new(move || limits.limit(facts())),
            save_token: settings.save_token,
            wake: Arc::new(move || wakes.wake()),
        };
        Ok(Self {
            account: settings.account,
            credentials: forge,
            listener: Arc::new(RelayListener::new(http.clone(), listening)),
            http,
            shared,
        })
    }
}

fn job(placed: Placed) -> ForgeJob {
    let Placed {
        run, runtime, runner, ..
    } = placed;
    let about = run.job;
    let name = about
        .as_ref()
        .map_or_else(|| run.route_id.clone(), |job| job.name.clone());
    let repository = about.as_ref().and_then(|job| job.repo.clone());
    ForgeJob {
        correlation: Some(JobCorrelation {
            job_id: Some(run.route_id),
            workflow: about.and_then(|job| job.workflow),
            job_name: Some(name.clone()),
            repository: repository.clone(),
            ..JobCorrelation::default()
        }),
        repository,
        runtime_hint: Some(runtime),
        is_assigned: runner.is_some(),
        runner_name: runner,
        ..ForgeJob::new(name)
    }
}

#[async_trait]
impl Forge for RelayForge {
    fn id(&self) -> ForgeId {
        ForgeId::KinhinRelay
    }

    fn name(&self) -> String {
        ForgeId::KinhinRelay.display_name().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.credentials
    }

    fn account(&self) -> AccountName {
        self.account.clone()
    }

    /// Relay chooses the pool, whatever the job asks for.
    fn labels(&self) -> Vec<String> {
        Vec::new()
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::JitConfig
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::Deregisters
    }

    /// Relay sends the jobs of every repository in its workspaces.
    fn covers_many_repositories(&self) -> bool {
        true
    }

    fn attributes_by_repo(&self) -> bool {
        true
    }

    /// The runner knows where to go from its config.
    fn registration_url(&self) -> String {
        "https://github.com".to_owned()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Err(RelayError::NoRegistrationToken.into())
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let started = self.listener.runs().into_iter().filter(|placed| placed.is_started);
        let runners = started.filter_map(|placed| placed.runner);
        Ok(runners.map(|name| ForgeRunner::online(&*name, &*name, true)).collect())
    }

    /// GitHub removes it after its job.
    async fn delete_runner(&self, _id: &str) -> Result<(), ForgeError> {
        Ok(())
    }

    /// The jobs that are here, those with an instance too. When there is no connection, that is no empty queue.
    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        if let Some(problem) = self.listener.snapshot().problem {
            return Err(problem.into());
        }
        Ok(self.listener.runs().into_iter().map(job).collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let started = self.listener.runs().into_iter().filter(|placed| placed.is_started);
        Ok(started.map(job).collect())
    }

    /// What GitHub told Relay about it.
    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let finished = self.listener.snapshot().finished;
        let of_job = finished.iter().find(|run| Some(&run.route_id) == job.job_id.as_ref());
        Ok(of_job.map(|run| JobOutcome {
            result: JobResult::from_github(Some(&run.conclusion)),
            ..JobOutcome::default()
        }))
    }

    fn listener(&self) -> Option<&dyn ListenerForge> {
        Some(self)
    }

    fn pushed_runs(&self) -> Option<&dyn PushedRunsForge> {
        Some(self)
    }
}

impl ListenerForge for RelayForge {
    fn listeners(&self) -> Vec<Arc<dyn ForgeListener>> {
        vec![Arc::<RelayListener>::clone(&self.listener)]
    }

    /// A runtime whose image is missing has no room, so `closed` says nothing new.
    fn offer(&self, slots: &BTreeMap<RuntimeId, usize>, _closed: &BTreeSet<String>) {
        *self.shared.room.lock().unwrap_or_else(PoisonError::into_inner) = Some(slots.clone());
    }

    fn notify(&self, wake: Wake) {
        *self.shared.wake.lock().unwrap_or_else(PoisonError::into_inner) = Some(wake);
    }
}

#[async_trait]
impl PushedRunsForge for RelayForge {
    fn claim_run(&self, runner: &str, runtime: RuntimeId) -> Option<Secret<String>> {
        self.listener.claim(runner, Some(runtime)).map(|run| run.jit_config)
    }

    fn run_started(&self, runner: &str, cpus: u32, memory_mb: u32) {
        self.listener.runner_started(runner, cpus, memory_mb);
    }

    fn run_uses(&self, runner: &str, usage: &ResourceUsage) {
        self.listener.record_usage(runner, usage);
    }

    fn run_ended(&self, runner: &str, succeeded: bool, message: Option<String>) {
        self.listener.runner_ended(runner, succeeded, message);
    }

    fn runner_process_script(&self) -> String {
        runner_process_script()
    }

    fn runner_process_from_output(&self, output: &str) -> Option<RunnerProcess> {
        runner_process_from_output(output)
    }

    async fn set_paused(&self, is_paused: bool) -> Result<(), ForgeError> {
        // The token may be another one than at the start.
        let machine = RelayMachine::new(self.http.clone(), self.listener.credentials());
        Ok(machine.set_paused(is_paused).await?)
    }
}
