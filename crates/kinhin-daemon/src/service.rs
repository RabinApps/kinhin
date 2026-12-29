//! What the daemon does with a call. `Daemon.handle`, `Daemon.reload` and `FleetEngine.handOver`.
//!
//! Without a usable config or token there is no engine. The daemon keeps running all the same, which Swift's does not:
//! `status` says what is missing, and everything that may have changed that tries again (`reload_config`, a new token,
//! `start`). That is setup mode.

mod accounts;
mod bench;
mod containers;
mod credentials;
mod examine;
mod isolation;
mod jobs;
mod library;
mod migration;
mod pin;
mod probe;
mod reload;
mod runtimes;
mod task_check;
mod task_edit;
mod tools;
mod transfer;
mod upkeep;
mod video;
mod workflow;

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::Config;
use kinhin_core::host;
use kinhin_core::log::Log;
use kinhin_domain::{ForgeId, HostOs, Redactor, Secret};
use kinhin_features::alerts::Situation;
use kinhin_features::sandbox::no_own_user_choice;
use kinhin_features::telemetry::Service as Telemetry;
use kinhin_fleet::{Engine, ProjectBuild, StartError};
use kinhin_runtimes::CpuMeter;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{self, EtaRebuildReply, MachineJobKind, RpcMethod, SetupProblem};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::alerting::situation;
use crate::bench::Benchmarks;
use crate::dispatch::date;
use crate::handoff::Handoff;
use crate::library::SignIns;
use crate::machine_jobs::MachineJobs;
use crate::tasks::{Tasks, sandbox};
use crate::workshop::{Built, Gap};
use crate::{
    Answer, BoundedCache, Call, Client, Handler, Outside, Refusal, SetupError, Workshop, eta, fleet_status, healing,
    telemetry,
};

pub(crate) use accounts::saved;
pub use accounts::{AccountToken, TokenKey};
pub use migration::ConfigMigration;
pub use runtimes::{Room, RuntimesOverview};
pub use transfer::{ConfigExport, ImportPlan, MAX_IMPORT_BYTES, TransferError};

/// The methods that do nothing on `os`, which are about what that system does not have.
const fn unported_on(os: HostOs) -> &'static [RpcMethod] {
    if no_own_user_choice(os).is_none() {
        &[]
    } else {
        &[RpcMethod::AllowOwnUserSandbox]
    }
}

/// The daemon's engine, or why there is none.
pub(crate) struct Service {
    workshop: Workshop,
    tasks: Tasks,
    jobs: MachineJobs,
    benchmarks: Benchmarks,
    sign_ins: SignIns,
    /// Reaches this daemon, for work that is one of its clients.
    daemon: Client,
    /// Is cancelled when this daemon ends.
    stop: CancellationToken,
    telemetry: Telemetry,
    /// Of kinhin, for clients.
    version: String,
    /// A leaf lock, held only to read or replace it. Changes come one at a time, because the server puts them in line.
    fleet: Mutex<Fleet>,
    /// How to start the first engine: what a restart handed over. It waits as long as there is none. A leaf lock too.
    handoff: Mutex<Option<Handoff>>,
    /// A leaf lock too.
    file: Mutex<FileNotes>,
    /// What Apple's containers used at the last `containers_list`.
    meter: CpuMeter,
    /// Whoever repairs the access to the tokens has it.
    repair: tokio::sync::Mutex<()>,
}

/// What the daemon does beside its fleet.
pub(crate) struct Work {
    pub(crate) tasks: Tasks,
    pub(crate) jobs: MachineJobs,
    pub(crate) benchmarks: Benchmarks,
    /// Is cancelled when the daemon ends.
    pub(crate) stop: CancellationToken,
}

/// What is known about the config file while the fleet runs with an older one.
#[derive(Default)]
struct FileNotes {
    /// The revision that was there when the fleet took the file over last.
    used: Option<String>,
    /// The last look at it, so that it is only read as a config when it changed.
    checked: Option<FileNote>,
    /// Why the last `reload_config` did not use it. That can be more than the file shows, such as a refused token.
    refused: Option<FileNote>,
}

/// The config file as it is now, next to the one the fleet uses.
#[derive(Default)]
struct FileState {
    /// Why it is not in use, if something is wrong with it.
    problem: Option<String>,
    /// It is not the one that was taken over last.
    is_changed: bool,
}

#[derive(Clone)]
struct FileNote {
    /// Of the file that this is about.
    revision: String,
    problem: Option<String>,
}

#[derive(Clone)]
enum Fleet {
    /// Setup mode, and what is in the way.
    Missing(Gap),
    Present(Arc<Built>),
}

/// Whether a new engine starts its fleet.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Launch {
    /// As for a daemon that starts: the restart's handoff, `autostart:` and the run stamp decide.
    AsConfigured,
    /// The user asked for it.
    Now,
}

impl Service {
    /// A service without an engine. [`open`](Self::open) makes it.
    pub(crate) fn new(
        workshop: Workshop,
        Work {
            tasks,
            jobs,
            benchmarks,
            stop,
        }: Work,
        daemon: Client,
        handoff: Option<Handoff>,
        version: String,
    ) -> Self {
        Self {
            telemetry: telemetry::service(&workshop, &version),
            workshop,
            tasks,
            jobs,
            benchmarks,
            sign_ins: SignIns::new(),
            daemon,
            stop,
            version,
            fleet: Mutex::new(Fleet::Missing(Gap {
                problem: SetupProblem::Other,
                reason: "the daemon is starting".to_owned(),
            })),
            handoff: Mutex::new(handoff),
            file: Mutex::default(),
            meter: CpuMeter::new(),
            repair: tokio::sync::Mutex::default(),
        }
    }

    /// Makes the engine, and starts its fleet when that is due. What goes wrong is logged and in the status.
    pub(crate) async fn open(&self) {
        if let Err(error) = self.set_up(Launch::AsConfigured).await {
            let text = format!("no fleet yet: {error}. Waiting for a change (`kinhin start` tries again)");
            self.log().error("daemon", &text);
        }
    }

    /// Ends the telemetry. Its last messages may take as long as `limit`.
    pub(crate) async fn end_telemetry(&self, limit: Duration) {
        self.telemetry.shut_down(limit).await;
    }

    /// Leaves the instances for the next daemon.
    pub(crate) async fn detach(&self) {
        if let Fleet::Present(built) = self.fleet() {
            built.engine.detach().await;
        }
    }

    fn log(&self) -> &Log {
        &self.workshop.log
    }

    fn lock(&self) -> MutexGuard<'_, Fleet> {
        self.fleet.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn fleet(&self) -> Fleet {
        self.lock().clone()
    }

    fn engine(&self) -> Result<Arc<Engine>, Refusal> {
        match self.fleet() {
            Fleet::Present(built) => Ok(Arc::clone(&built.engine)),
            Fleet::Missing(Gap { reason, .. }) => Err(Refusal::new(format!("the daemon has no fleet yet: {reason}"))),
        }
    }

    /// Makes the first engine, and says how its start went when that was due. On failure the reason is in the status from
    /// then on.
    async fn set_up(&self, launch: Launch) -> Result<Result<(), StartError>, SetupError> {
        let revision = self.config_revision().await;
        let built = self.workshop.engine().await;
        let built = built.inspect_err(|error| *self.lock() = Fleet::Missing(Gap::from(error)))?;
        self.notes().used = revision;
        // Before the fleet starts, so that nothing of it is missed.
        self.telemetry.apply(&built.config.telemetry).await;
        let engine = Arc::clone(&built.engine);
        let autostart = built.config.fleet.autostart;
        let accounts: Vec<_> = built.config.accounts.iter().map(|it| it.name.to_string()).collect();
        *self.lock() = Fleet::Present(Arc::new(built));
        let handoff = self.handoff.lock().unwrap_or_else(PoisonError::into_inner).take();
        if handoff.is_some_and(|handoff| handoff.paused) {
            engine.pause();
        }
        let ran_this_boot = self.workshop.run_stamp().ran_this_boot();
        if launch == Launch::Now || starts_fleet(handoff, autostart, ran_this_boot) {
            let text = format!("starting engine for {}", accounts.join(", "));
            self.log().info("daemon", &text);
            return Ok(self.start_engine(&engine).await);
        } else if handoff.is_some() {
            let text = "the fleet was stopped before the restart; leaving it stopped";
            self.log().info("daemon", text);
        } else {
            let text = "autostart is off; leaving the fleet stopped until it is started";
            self.log().info("daemon", text);
        }
        Ok(Ok(()))
    }

    /// Starts the fleet of `engine`. While no forge answers, it goes on trying by itself.
    async fn start_engine(&self, engine: &Engine) -> Result<(), StartError> {
        let started = engine.start_or_keep_trying().await;
        started.inspect_err(|error| self.log().error("daemon", &format!("engine did not start: {error}")))
    }

    /// Starts the fleet, or says why it did not start. Swift answers yes then, and only its status tells.
    async fn start(&self) -> Result<Answer, Refusal> {
        let started = match self.fleet() {
            Fleet::Present(built) => self.start_engine(&built.engine).await,
            Fleet::Missing(_) => self.set_up(Launch::Now).await?,
        };
        started.map_err(|error| Refusal::new(self.workshop.without_secrets(&not_started(&error), None)))?;
        Ok(Answer::empty())
    }

    /// Uses a new token, which the caller stored already.
    async fn replace_token(&self, account: &str, token: &SecretText) -> Result<Answer, Refusal> {
        match self.fleet() {
            Fleet::Present(built) => {
                let token = Secret::new(token.expose().to_owned());
                built.engine.replace_token(account, token).await?;
            }
            // How the start went is in the status.
            Fleet::Missing(_) => drop(self.set_up(Launch::AsConfigured).await?),
        }
        Ok(Answer::empty())
    }

    /// Uses a new token for the GitHub account named `github`, else for the first one.
    async fn replace_github_token(&self, token: &SecretText) -> Result<Answer, Refusal> {
        let account = match self.fleet() {
            Fleet::Present(built) => {
                let mut accounts = built.config.accounts.iter().filter(|it| it.forge == ForgeId::GitHub);
                let first = accounts.clone().next();
                let named = accounts.find(|it| it.name.as_str() == ForgeId::GitHub.as_str());
                let Some(account) = named.or(first) else {
                    let text = "GitHub token replaced but GitHub is not configured — ignoring";
                    self.log().warn("engine", text);
                    return Ok(Answer::empty());
                };
                account.clone()
            }
            Fleet::Missing(_) => {
                drop(self.set_up(Launch::AsConfigured).await?);
                return Ok(Answer::empty());
            }
        };
        let answer = self.replace_token(account.name.as_str(), token).await?;
        let text = format!("GitHub credentials replaced (scope: {})", account.scope);
        self.log().info("engine", &text);
        Ok(answer)
    }

    /// The fleet for the webhooks, if there is one.
    pub(crate) fn situation(&self) -> Option<Situation> {
        match self.fleet() {
            Fleet::Present(built) => Some(situation(&built)),
            Fleet::Missing(_) => None,
        }
    }

    /// What to keep within `tart_cache:`, while a fleet runs that has bounds for it.
    pub(crate) fn pulled_images(&self) -> Option<Arc<dyn BoundedCache>> {
        self.outside_of_running(|outside, config| outside.pulled_images(config))
    }

    /// The same for `toolchain_cache:`.
    pub(crate) fn toolchain_downloads(&self) -> Option<Arc<dyn BoundedCache>> {
        self.outside_of_running(|outside, config| outside.toolchain_downloads(config))
    }

    /// The cache that `find` finds for the config of the fleet, while it runs.
    fn outside_of_running(
        &self,
        find: fn(&dyn Outside, &Config) -> Option<Arc<dyn BoundedCache>>,
    ) -> Option<Arc<dyn BoundedCache>> {
        match self.fleet() {
            Fleet::Present(built) if built.engine.status().running => find(&*self.workshop.outside, &built.config),
            Fleet::Present(_) | Fleet::Missing(_) => None,
        }
    }

    /// What says which config file is there now.
    async fn config_revision(&self) -> Option<String> {
        let workshop = self.workshop.clone();
        // It fails only when the process ends.
        spawn_blocking(move || workshop.config_revision()).await.ok()
    }

    fn notes(&self) -> MutexGuard<'_, FileNotes> {
        self.file.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// How the config file as it is now differs from the one the fleet uses. Swift's status does not say it. Like Swift,
    /// the daemon only takes a changed file over when a client asks for it: whoever edits by hand saves more than once,
    /// and half of a change can be a config too.
    async fn file_state(&self) -> FileState {
        let (workshop, checked) = (self.workshop.clone(), self.notes().checked.clone());
        let look = spawn_blocking(move || {
            let revision = workshop.config_revision();
            let known = checked.filter(|note| note.revision == revision);
            known.unwrap_or_else(|| FileNote {
                problem: workshop.file_problem(),
                revision,
            })
        });
        // Whoever asks for the status gets one, also when this breaks down.
        let Ok(note) = look.await else {
            return FileState::default();
        };
        let mut notes = self.notes();
        let refused = notes
            .refused
            .clone()
            .filter(|refused| refused.revision == note.revision);
        let is_changed = notes.used.as_ref().is_some_and(|used| *used != note.revision);
        notes.checked = Some(note.clone());
        drop(notes);
        let problem = refused.unwrap_or(note).problem.map(|problem| {
            let text = format!("config.yaml is not in use: {problem} — the fleet goes on with the config it had");
            self.workshop.without_secrets(&text, None)
        });
        FileState { problem, is_changed }
    }

    async fn status(&self, include_usage: bool) -> Result<Answer, Refusal> {
        let mut status: rpc::FleetStatus = match self.fleet() {
            Fleet::Present(built) => {
                let FileState { problem, is_changed } = self.file_state().await;
                let is_partitioned = built.config.runtimes.is_some();
                let mut status = fleet_status::on_the_wire(built.engine.status(), is_partitioned);
                status.config_changed = Some(is_changed);
                if let Some(problem) = problem {
                    fleet_status::add_file_problem(&mut status, problem);
                }
                if include_usage {
                    fleet_status::add_usage(&mut status, &built.engine.usage().await);
                }
                status
            }
            Fleet::Missing(Gap { reason, .. }) => {
                let reason = self.workshop.redactor.redact(&reason);
                fleet_status::without_fleet(&reason, date(self.workshop.clock.wall())?)
            }
        };
        status.running_tasks = Some(fleet_status::number(self.tasks.running()));
        let benchmark = self.benchmarks.is_running().then_some(MachineJobKind::Benchmark);
        status.machine_job = self.jobs.running().or(benchmark);
        Answer::with(&status)
    }
}

#[async_trait]
impl Handler for Service {
    fn unported(&self) -> &[RpcMethod] {
        unported_on(host::OS)
    }

    async fn handle(&self, call: Call) -> Result<Answer, Refusal> {
        match call {
            Call::Status { include_usage } => return self.status(include_usage).await,
            Call::Start => return self.start().await,
            Call::ReloadConfig => self.reload().await?,
            Call::ReplaceAccountToken { account, token } => return self.replace_token(&account, &token).await,
            Call::ReplaceToken { token } => return self.replace_github_token(&token).await,
            Call::Stop => self.engine()?.stop().await,
            Call::Pause => self.engine()?.pause(),
            // Without a fleet only the tasks are held back.
            Call::Resume => {
                self.tasks.scheduler.undrain();
                self.if_present(Engine::resume);
            }
            Call::Drain { lease } => {
                self.tasks.scheduler.drain(lease);
                self.if_present(|engine| engine.drain(lease));
            }
            Call::Undrain => {
                self.tasks.scheduler.undrain();
                self.if_present(Engine::undrain);
            }
            Call::Shutdown => {
                self.log().info("daemon", "a client asked the daemon to end");
                // The server still sends the answers of the calls that run.
                self.stop.cancel();
            }
            Call::CancelTasks => self.tasks.cancel_all().await,
            Call::TaskList => return self.tasks.list().await,
            Call::TaskDetail { name } => return self.tasks.detail(name).await,
            Call::TaskLog { id } => return self.tasks.log(id).await,
            Call::TaskRun { name } => self.tasks.run(&name).await?,
            Call::TaskCancel { id } => self.tasks.cancel(&id)?,
            Call::TaskSetEnabled { name, is_enabled } => self.tasks.set_enabled(name, is_enabled).await?,
            Call::TaskSave(change) => return self.save_task(change).await,
            Call::TaskPreview(change) => return self.preview_task(change).await,
            Call::TaskAnalyze { path } => return self.analyze_task(path).await,
            Call::WorkflowRead { path } => return self.read_workflow(path).await,
            Call::Video(asked) => return self.videos(asked).await,
            Call::Library(asked) => return self.library(asked).await,
            Call::TaskCheck(change) => return self.check_task(change).await,
            Call::TaskCheckReport { id } => return self.tasks.check_report(&id),
            Call::DeleteVm { id } => self.engine()?.delete_vm(&id).await?,
            Call::PipelineDetail { id } => return payload(self.engine()?.pipeline_detail(&id).await?.as_ref()),
            Call::PipelineLog(asked) => {
                let step = asked.step_index.map(|index| index.to_string());
                let engine = self.engine()?;
                let log = engine.pipeline_log(&asked.id, &asked.job_id, step.as_deref()).await?;
                return payload(log.as_ref());
            }
            Call::RequeueQueuedJobs { forge } => self.engine()?.requeue_queued_jobs(known(&forge)?).await?,
            Call::SkipQueuedJobs { forge } => self.engine()?.skip_queued_jobs(known(&forge)?).await?,
            Call::PinQueuedJob(asked) => match asked.index {
                Some(index) => self.engine()?.pin_job_at(&asked.id, index)?,
                None => self.engine()?.pin_job(&asked.id)?,
            },
            Call::UnpinQueuedJob { id } => self.engine()?.unpin_job(&id)?,
            Call::BenchStart(options) => return self.start_benchmark(options).await,
            Call::BenchStatus { run_id } => return Answer::with(&self.benchmarks.status(run_id.as_deref())?),
            Call::BenchCancel { run_id } => self.benchmarks.cancel(run_id.as_deref())?,
            Call::BenchReports => return self.bench_reports().await,
            Call::BenchReport { run_id } => return self.bench_report(run_id).await,
            Call::HealingStatus => return Answer::with(&healing::on_the_wire(self.engine()?.healing())),
            Call::HealingApprove { id } => self.engine()?.approve_healing(&id).await?,
            Call::HealingDismiss { id } => self.engine()?.dismiss_healing(&id).await?,
            Call::EtaStatus => return Answer::with(&eta::on_the_wire(self.engine()?.eta_status().await)),
            Call::EtaClear => self.engine()?.eta_clear().await?,
            Call::EtaRebuild => return self.rebuild_eta().await,
            Call::HostInfo => return self.host_info().await,
            Call::IsolationStatus => return self.isolation_status().await,
            Call::AllowOwnUserSandbox { is_allowed } => sandbox(&self.workshop).choose_own_user(is_allowed).await?,
            Call::SetupStatus => return self.setup_status().await,
            Call::RuntimesStatus => return self.runtimes_status().await,
            Call::PinImage { reference } => return pin::pin_image(&reference).await,
            Call::JobStart(job) => return self.start_job(job).await,
            Call::JobStatus { id, after_line } => {
                return payload(self.jobs.status(id.as_deref(), after_line)?.as_ref());
            }
            Call::JobCancel { id } => self.jobs.cancel(&id)?,
            Call::CredentialStatus => return self.credential_status().await,
            Call::CredentialSet { owner, token } => return self.set_credential(owner, token).await,
            Call::CredentialDelete { owner } => return self.delete_credential(owner).await,
            Call::CredentialRepair => return self.repair_credentials().await,
            Call::AlertsTest { name } => return self.test_alerts(&name).await,
            Call::Container(asked) => return self.containers(asked).await,
            Call::ForgeProbe(target) => return self.probe_forge(target).await,
            Call::ConfigGet => return self.config_file().await,
            Call::ConfigValidate { text } => return self.validate_config(text).await,
            Call::ConfigEdit { revision, change } => return self.edit_config(revision, change).await,
            Call::ToolchainsOverview => return self.workshop.answer_overview(self.project_builds()).await,
            Call::ToolchainsInspect(asked) => return self.workshop.answer_inspection(&asked).await,
            Call::Doctor { check_tokens } => return self.doctor(check_tokens).await,
            Call::TelemetryStatus => return Answer::with(&telemetry::on_the_wire(self.telemetry.status())?),
        }
        Ok(Answer::empty())
    }
}

impl Service {
    async fn rebuild_eta(&self) -> Result<Answer, Refusal> {
        let engine = self.engine()?;
        let rebuilt = engine.eta_rebuild().await?;
        let enabled = engine.records_jobs();
        Answer::with(&EtaRebuildReply { enabled, rebuilt })
    }

    /// The images for projects that the engine makes or could not make.
    fn project_builds(&self) -> Vec<ProjectBuild> {
        match self.fleet() {
            Fleet::Present(built) => built.engine.project_builds(),
            Fleet::Missing(_) => Vec::new(),
        }
    }

    fn if_present(&self, act: impl FnOnce(&Engine)) {
        if let Fleet::Present(built) = self.fleet() {
            act(&built.engine);
        }
    }
}

/// Whether a daemon that starts also starts its fleet. A restart's handoff wins; then `autostart:`, except that a fleet
/// this boot never stopped (the daemon crashed or was killed) is taken back. `Daemon.startsFleet`.
fn starts_fleet(handoff: Option<Handoff>, autostart: bool, ran_this_boot: bool) -> bool {
    handoff.map_or(autostart || ran_this_boot, |handoff| !handoff.stopped)
}

/// The answer to a start that came to nothing.
fn not_started(error: &StartError) -> String {
    let goes_on = match error {
        StartError::NoForge(_) => ". It tries again by itself, with growing pauses",
        StartError::Stopped | StartError::Failed => "",
    };
    format!("the fleet did not start: {error}{goes_on}")
}

fn payload(payload: Option<&impl serde::Serialize>) -> Result<Answer, Refusal> {
    payload.map_or_else(|| Ok(Answer::empty()), Answer::with)
}

/// `forge` in the words of the engine. The dispatcher has refused the forges that this version does not know.
fn known(forge: &rpc::ForgeId) -> Result<ForgeId, Refusal> {
    ForgeId::from_raw(forge.as_str()).ok_or(Refusal::new(format!("unknown forge '{}'", forge.as_str())))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_mac_names_the_question_for_an_administrator() {
        let is_named = |os| !unported_on(os).contains(&RpcMethod::AllowOwnUserSandbox);
        assert_eq!(unported_on(HostOs::MacOs), []);
        assert_eq!(
            [HostOs::MacOs, HostOs::Linux, HostOs::Windows].map(is_named),
            [true, false, false]
        );
    }

    #[test]
    fn only_a_start_without_a_forge_is_tried_again() {
        for (error, expected) in [
            (
                StartError::NoForge("down".to_owned()),
                "down. It tries again by itself, with growing pauses",
            ),
            (StartError::Stopped, "the fleet was stopped before it had started"),
            (StartError::Failed, "the fleet engine failed while it started"),
        ] {
            assert_eq!(not_started(&error), format!("the fleet did not start: {expected}"));
        }
    }
}
