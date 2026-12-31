//! Requests as typed calls. The parameters are those of `Daemon+Requests.swift`, and the hints for wrong ones those of
//! `Daemon+Handler.swift`.

mod config_edit;
mod container;
mod job;
mod library;
mod task;
mod video;

use std::time::Duration;

use kinhin_config::token_name;
use kinhin_core::log::Log;
use kinhin_domain::AccountName;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    AccountTokenReplaceRequest, AlertsTestRequest, AllowOwnUserSandboxRequest, BenchReportRequest, BenchStatusRequest,
    BenchmarkOptions, BenchmarkOptionsIntensity, BenchmarkOptionsSuite, ConfigValidateRequest, CredentialDeleteRequest,
    CredentialSetRequest, DoctorRequest, EtaStoreRequest, ForgeId, ForgeJobsRequest, ForgeProbeRequest,
    GiteaTokenReplaceRequest, HealingEventRequest, PinImageRequest, PipelineLogRequest, QueuedJobRequest, RpcMethod,
    RpcRequest, RuntimeId, StatusRequest, TaskAnalyzeRequest, TaskEnabledRequest, TaskNameRequest, TaskRunIdRequest,
    TokenReplaceRequest, ToolchainsInspectRequest, VmDeleteRequest, WorkflowReadRequest,
};
use serde::de::DeserializeOwned;

use crate::wire::describe;

pub use config_edit::ConfigChange;
pub use container::{ContainerAction, ContainerCall};
pub use job::MachineJob;
pub use library::LibraryCall;
pub use task::TaskChange;
pub use video::VideoCall;

/// How long a drain asked for over the RPC lasts unless it is asked for again: whoever waits for it may be killed and
/// never lift it. Far longer than the time between two requests and than the restart they are for (`DrainHold.lease`).
pub const DRAIN_LEASE: Duration = Duration::from_mins(5);

/// What a client asks of the engine, one variant per method, with its parameters read and checked. The comments say what
/// each [`Answer`](crate::Answer) carries; without one it is empty.
#[derive(Clone, Debug, PartialEq)]
pub enum Call {
    /// Answers a `FleetStatus`.
    Status {
        /// Whether to sample the CPU and memory in use.
        include_usage: bool,
    },
    /// Starts the fleet.
    Start,
    /// Stops the fleet.
    Stop,
    /// Starts no new instances until resumed.
    Pause,
    /// Lifts a pause, and a drain too, even one that someone still waits for.
    Resume,
    /// Starts no new instances or tasks ahead of a restart.
    Drain {
        /// How long that lasts unless this call comes again, not counting time asleep.
        lease: Duration,
    },
    /// Lifts a drain.
    Undrain,
    /// Ends the daemon as a request of the system does: the instances and their jobs stay for the next one. Answered first.
    Shutdown,
    /// Cancels the tasks that are running. It does not wait its turn behind the changes.
    CancelTasks,
    /// Answers a `TaskListReply`.
    TaskList,
    /// Answers a `TaskDetailReply`.
    TaskDetail {
        /// The name of the task.
        name: String,
    },
    /// Answers a `TaskLogReply`.
    TaskLog {
        /// The run, or the start of its id.
        id: String,
    },
    /// Runs a task now, or lines it up. Returns once that is decided.
    TaskRun {
        /// The name of the task.
        name: String,
    },
    /// Stops a run. Does not wait for its end.
    TaskCancel {
        /// The run.
        id: String,
    },
    /// Lets the schedule start a task, or not.
    TaskSetEnabled {
        /// The name of the task.
        name: String,
        /// Whether it may.
        is_enabled: bool,
    },
    /// Adds a task to the config file or changes one, with its secrets: all of it or nothing.
    TaskSave(Box<TaskChange>),
    /// Says what saving a task would come to. Answers a `TaskPreviewReply`.
    TaskPreview(Box<TaskChange>),
    /// Proposes a task for a file or folder of this machine, which is only read. Answers a `TaskAnalyzeReply`.
    TaskAnalyze {
        /// Its absolute path.
        path: String,
    },
    /// Reads a workflow file of this machine and runs nothing of it. Answers a `WorkflowReadReply`.
    WorkflowRead {
        /// Its absolute path.
        path: String,
    },
    /// Something about videos and their music.
    Video(VideoCall),
    /// Something about the image library of Kinhin Pro.
    Library(LibraryCall),
    /// Runs a task once, saved or not, to see whether it can run here. Answers a `TaskCheckReply` once that has started.
    TaskCheck(Box<TaskChange>),
    /// Says what a check found. Answers a `TaskCheckReportReply`, which is empty while the check goes on.
    TaskCheckReport {
        /// The id in the `TaskCheckReply`.
        id: String,
    },
    /// Deletes an instance.
    DeleteVm {
        /// The instance.
        id: String,
    },
    /// Answers the `PipelineDetail` of the job an instance runs, or nothing when it runs none.
    PipelineDetail {
        /// The instance.
        id: String,
    },
    /// Answers the `PipelineLog` of a step or a job, or nothing when there is none.
    PipelineLog(PipelineLogRequest),
    /// Runs the queued jobs of a forge again.
    RequeueQueuedJobs {
        /// A forge this version knows.
        forge: ForgeId,
    },
    /// Cancels the queued jobs of a forge.
    SkipQueuedJobs {
        /// A forge this version knows.
        forge: ForgeId,
    },
    /// Runs a queued job next.
    PinQueuedJob(QueuedJobRequest),
    /// Lifts a pin.
    UnpinQueuedJob {
        /// The job, or the start of its id.
        id: String,
    },
    /// Uses another GitHub token. The caller stored it already.
    ReplaceToken {
        /// The token.
        token: SecretText,
    },
    /// Uses another token for an account. The caller stored it already. `replace_gitea_token` and
    /// `replace_forgejo_token` arrive as this too.
    ReplaceAccountToken {
        /// The account.
        account: String,
        /// The token.
        token: SecretText,
    },
    /// Reads the config file again.
    ReloadConfig,
    /// Starts a benchmark in the background. Answers a `BenchStartReply` at once.
    BenchStart(BenchmarkOptions),
    /// Answers a `BenchmarkRunStatus`.
    BenchStatus {
        /// The run, or the most recent one.
        run_id: Option<String>,
    },
    /// The benchmarks that left a report. Answers a `BenchReportsReply`.
    BenchReports,
    /// Answers the `BenchmarkReport` of a run.
    BenchReport {
        /// The id, which is never part of a path.
        run_id: String,
    },
    /// Cancels a benchmark. It does not wait its turn behind the changes.
    BenchCancel {
        /// The run, or the most recent one.
        run_id: Option<String>,
    },
    /// Answers a `HealingSnapshot`.
    HealingStatus,
    /// Carries out a fix that waits for approval.
    HealingApprove {
        /// The event.
        id: String,
    },
    /// Closes a healing event.
    HealingDismiss {
        /// The event.
        id: String,
    },
    /// Answers a `TelemetryStatus`.
    TelemetryStatus,
    /// Answers an `ETAStatus`.
    EtaStatus,
    /// Forgets how long finished jobs took.
    EtaClear,
    /// Looks for finished jobs that are not recorded. Answers an `ETARebuildReply`.
    EtaRebuild,
    /// Answers a `HostInfoReply`.
    HostInfo,
    /// Answers an `IsolationStatusReply`.
    IsolationStatus,
    /// Lets sandboxed tasks run as the user themselves, or not.
    AllowOwnUserSandbox {
        /// Whether they may.
        is_allowed: bool,
    },
    /// Answers a `SetupStatusReply`.
    SetupStatus,
    /// Answers a `RuntimesStatusReply`.
    RuntimesStatus,
    /// Asks a registry which version an image has now. Answers a `PinImageReply`.
    PinImage {
        /// The image, without a digest.
        reference: String,
    },
    /// Starts long work. Answers a `JobStartReply` at once.
    JobStart(MachineJob),
    /// Answers a `JobStatusReply`, or nothing when there was no job yet.
    JobStatus {
        /// The job, or the newest one.
        id: Option<String>,
        /// How many lines of its output the client has seen.
        after_line: u64,
    },
    /// Asks long work to end. Does not wait for that.
    JobCancel {
        /// The job.
        id: String,
    },
    /// Answers a `CredentialStatusReply`.
    CredentialStatus,
    /// Stores a token and lets the fleet use it. Answers a `CredentialSetReply`.
    CredentialSet {
        /// Whose token it is.
        owner: TokenOwner,
        /// The token.
        token: SecretText,
    },
    /// Removes a stored token.
    CredentialDelete {
        /// Whose token it is.
        owner: TokenOwner,
    },
    /// Reads every stored token, where the system may ask the user for access. Answers a `CredentialRepairReply`.
    CredentialRepair,
    /// Sends a test message to a webhook of `alerts:`, also while alerts are off.
    AlertsTest {
        /// The name of the webhook.
        name: String,
    },
    /// Something about the containers and volumes of this machine.
    Container(ContainerCall),
    /// Lets a forge say what a token can do. Answers a `ForgeProbeReply`.
    ForgeProbe(ProbeTarget),
    /// Answers a `ConfigReply`.
    ConfigGet,
    /// Answers a `ConfigValidation`.
    ConfigValidate {
        /// What to check, or the config file.
        text: Option<String>,
    },
    /// Changes the config file and reads it again. Answers a `ConfigEditReply`.
    ConfigEdit {
        /// The revision of the file that the change was made for.
        revision: String,
        /// What changes.
        change: ConfigChange,
    },
    /// Answers a `ToolchainsOverviewReply`.
    ToolchainsOverview,
    /// Reads the repositories of `projects:` on their forges. Answers a `ToolchainsInspectReply`.
    ToolchainsInspect(ToolchainsInspectRequest),
    /// Answers a `DoctorReply`.
    Doctor {
        /// Whether to ask the forges about the tokens.
        check_tokens: bool,
    },
}

/// The account that a token is tried for. It need not be in the config.
#[derive(Clone, Debug, PartialEq)]
pub struct ProbeTarget {
    /// The forge.
    pub forge: kinhin_domain::ForgeId,
    /// The name of the account.
    pub name: AccountName,
    /// What it covers, or nothing while that is not chosen.
    pub scope: String,
    /// The address of the forge's server, or `None` for the hosted one.
    pub instance: Option<String>,
    /// The token may be sent over plain http.
    pub allow_insecure_http: bool,
    /// The token, or `None` for the one that is stored for the account.
    pub token: Option<SecretText>,
}

/// What a stored token is for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TokenOwner {
    /// An account of a forge.
    Account {
        /// The forge.
        forge: kinhin_domain::ForgeId,
        /// The name of the account.
        name: AccountName,
    },
    /// The webhooks that have this name as `headers_keychain`.
    Webhook(String),
}

impl TokenOwner {
    /// The webhooks with this `headers_keychain`, or `None` when it cannot have that value.
    #[must_use]
    pub fn webhook(name: &str) -> Option<Self> {
        token_name(name).map(Self::Webhook)
    }
}

/// Who answers a request.
#[derive(Debug, PartialEq)]
pub(crate) enum Decoded {
    /// This crate, with the version and the methods.
    Ping,
    /// This crate, with the newest log lines.
    Logs,
    /// The engine.
    Call(Call),
}

/// Why a request is not a call.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Undecodable {
    /// This version does not know the method.
    Method,
    /// The parameters are missing or wrong. Holds what was expected.
    Payload(&'static str),
}

const NEEDS_ID: Undecodable = Undecodable::Payload(r#"expected {"id": "..."}"#);
const NEEDS_NAME: Undecodable = Undecodable::Payload(r#"expected {"name": "..."}"#);
const NEEDS_SWITCH: Undecodable = Undecodable::Payload(r#"expected {"name": "...", "enabled": true}"#);
const NEEDS_TASK: Undecodable = Undecodable::Payload(r#"expected {"task": {"name": "...", "run": "...", ...}}"#);
const NEEDS_PATH: Undecodable = Undecodable::Payload(r#"expected {"path": "..."}"#);
const NEEDS_JOB: Undecodable = Undecodable::Payload(r#"expected {"id": "...", "jobID": "..."}"#);
const NEEDS_FORGE: Undecodable = Undecodable::Payload(r#"expected {"forge": "github"}"#);
const NEEDS_PAT: Undecodable = Undecodable::Payload(r#"expected {"pat": "..."}"#);
const NEEDS_TOKEN: Undecodable = Undecodable::Payload(r#"expected {"token": "..."}"#);
const NEEDS_ACCOUNT: Undecodable = Undecodable::Payload(r#"expected {"account": "...", "token": "..."}"#);
const NEEDS_OWNER: Undecodable =
    Undecodable::Payload(r#"expected {"forge": "github", "name": "..."} or {"webhook": "..."}"#);
const NEEDS_OWNER_AND_TOKEN: Undecodable = Undecodable::Payload(
    r#"expected {"forge": "github", "name": "...", "token": "..."} or {"webhook": "...", "token": "..."}"#,
);
const NEEDS_TARGET: Undecodable = Undecodable::Payload(r#"expected {"forge": "github", "name": "..."}"#);
const NEEDS_REFERENCE: Undecodable = Undecodable::Payload(r#"expected {"reference": "..."}"#);
const NEEDS_REPOSITORY: Undecodable = Undecodable::Payload(r#"expected {"project"?: "owner/name", "ref"?: "..."}"#);
const NEEDS_TEXT: Undecodable = Undecodable::Payload(r#"expected {"text": "..."}"#);
const NEEDS_CHANGE: Undecodable =
    Undecodable::Payload(r#"expected {"revision": "...", "edits": [...]} or {"revision": "...", "text": "..."}"#);
const NEEDS_WORK: Undecodable = Undecodable::Payload(
    r#"expected {"kind": "install", "runtime": "docker", "method"?: "..."}, {"kind": "start_container_service"}, {"kind": "prepare_image", "runtime": "docker", "image"?: "..."}, {"kind": "install_sandbox", "part"?: "engine"}, {"kind": "run_command", "arguments": ["..."], "timeoutSeconds"?: 1800}, {"kind": "reset", "scope": "config", "confirmation"?: "..."}, {"kind": "test_workflow", "path": "...", "job"?: "..."}, {"kind": "make_video", "repository": "...", "video": "...", "fast"?: false}, {"kind": "save_library_image", "save": {...}} or {"kind": "use_library_image", "use": {...}}"#,
);
const NEEDS_PLACE: Undecodable = Undecodable::Payload(r#"expected {"id"?: "...", "afterLine"?: 0}"#);
/// The `eta_*` methods have no parameters yet, but Swift wants to see that.
const NEEDS_PERMISSION: Undecodable = Undecodable::Payload("expected {\"allowed\": bool}");
const NEEDS_NOTHING: Undecodable = Undecodable::Payload("expected {}");
const NEEDS_RUN: Undecodable = Undecodable::Payload(r#"expected {"runID": "..."}"#);
const NEEDS_OPTIONS: Undecodable = Undecodable::Payload("expected benchmark options");

/// Reads the parameters of `request`. It logs why wrong ones are, but never what they hold. Optional ones that are wrong
/// count as left out.
pub(crate) fn decode(request: &RpcRequest, log: &Log) -> Result<Decoded, Undecodable> {
    let payload = Payload { request, log };
    let run_id = || payload.read::<BenchStatusRequest>().and_then(|asked| asked.run_id);
    let call = match &request.method {
        RpcMethod::Ping => return Ok(Decoded::Ping),
        RpcMethod::Logs => return Ok(Decoded::Logs),
        RpcMethod::Status => Ok(payload.status()),
        RpcMethod::Start => Ok(Call::Start),
        RpcMethod::Stop => Ok(Call::Stop),
        RpcMethod::Pause => Ok(Call::Pause),
        RpcMethod::Resume => Ok(Call::Resume),
        RpcMethod::Drain => Ok(Call::Drain { lease: DRAIN_LEASE }),
        RpcMethod::Undrain => Ok(Call::Undrain),
        RpcMethod::Shutdown => Ok(Call::Shutdown),
        RpcMethod::CancelTasks => Ok(Call::CancelTasks),
        RpcMethod::TaskList
        | RpcMethod::TaskDetail
        | RpcMethod::TaskRun
        | RpcMethod::TaskLog
        | RpcMethod::TaskCancel
        | RpcMethod::TaskSetEnabled
        | RpcMethod::TaskSave
        | RpcMethod::TaskPreview
        | RpcMethod::TaskAnalyze
        | RpcMethod::TaskCheck
        | RpcMethod::TaskCheckReport
        | RpcMethod::WorkflowRead => payload.about_tasks(),
        RpcMethod::VideoProjects | RpcMethod::VideoCreate | RpcMethod::VideoMusicSearch | RpcMethod::VideoMusicAdd => {
            payload.about_videos().map(Call::Video)
        }
        RpcMethod::DeleteVm => payload.instance().map(|id| Call::DeleteVm { id }),
        RpcMethod::PipelineDetail => payload.instance().map(|id| Call::PipelineDetail { id }),
        RpcMethod::PipelineLog => payload.read().map(Call::PipelineLog).ok_or(NEEDS_JOB),
        RpcMethod::RequeueQueuedJobs => payload.forge().map(|forge| Call::RequeueQueuedJobs { forge }),
        RpcMethod::SkipQueuedJobs => payload.forge().map(|forge| Call::SkipQueuedJobs { forge }),
        RpcMethod::PinQueuedJob => payload.read().map(Call::PinQueuedJob).ok_or(NEEDS_ID),
        RpcMethod::UnpinQueuedJob => payload.job().map(|id| Call::UnpinQueuedJob { id }),
        RpcMethod::ReplaceToken => payload
            .read()
            .map(|swap: TokenReplaceRequest| Call::ReplaceToken { token: swap.pat })
            .ok_or(NEEDS_PAT),
        RpcMethod::ReplaceGiteaToken => payload.token_of(&ForgeId::Gitea),
        RpcMethod::ReplaceForgejoToken => payload.token_of(&ForgeId::Forgejo),
        RpcMethod::ReplaceAccountToken => payload.account_token(),
        RpcMethod::ReloadConfig => Ok(Call::ReloadConfig),
        RpcMethod::BenchStart => payload
            .read()
            .filter(is_known)
            .map(Call::BenchStart)
            .ok_or(NEEDS_OPTIONS),
        RpcMethod::BenchStatus => Ok(Call::BenchStatus { run_id: run_id() }),
        RpcMethod::BenchReports => Ok(Call::BenchReports),
        RpcMethod::BenchReport => payload
            .read()
            .map(|asked: BenchReportRequest| Call::BenchReport { run_id: asked.run_id })
            .ok_or(NEEDS_RUN),
        RpcMethod::BenchCancel => Ok(Call::BenchCancel { run_id: run_id() }),
        RpcMethod::ToolchainsOverview => Ok(Call::ToolchainsOverview),
        RpcMethod::ToolchainsInspect => payload.repositories(),
        RpcMethod::HealingStatus => Ok(Call::HealingStatus),
        RpcMethod::HealingApprove => payload.event().map(|id| Call::HealingApprove { id }),
        RpcMethod::HealingDismiss => payload.event().map(|id| Call::HealingDismiss { id }),
        RpcMethod::TelemetryStatus => Ok(Call::TelemetryStatus),
        RpcMethod::EtaStatus => Ok(Call::EtaStatus),
        RpcMethod::EtaClear => payload.nothing().map(|()| Call::EtaClear),
        RpcMethod::EtaRebuild => payload.nothing().map(|()| Call::EtaRebuild),
        RpcMethod::HostInfo => Ok(Call::HostInfo),
        RpcMethod::IsolationStatus => Ok(Call::IsolationStatus),
        RpcMethod::AllowOwnUserSandbox => payload.permission(),
        RpcMethod::SetupStatus => Ok(Call::SetupStatus),
        RpcMethod::RuntimesStatus => Ok(Call::RuntimesStatus),
        RpcMethod::PinImage => payload.read().map(pin_image).ok_or(NEEDS_REFERENCE),
        RpcMethod::JobStart => payload.read().and_then(job::start).ok_or(NEEDS_WORK),
        // Wrong parameters are no reason to show another job than the client meant.
        RpcMethod::JobStatus if request.payload.is_some() => payload.read().map(job::status).ok_or(NEEDS_PLACE),
        RpcMethod::JobStatus => Ok(job::NEWEST),
        RpcMethod::JobCancel => payload.read().map(job::cancel).ok_or(NEEDS_ID),
        RpcMethod::CredentialStatus
        | RpcMethod::CredentialSet
        | RpcMethod::CredentialDelete
        | RpcMethod::CredentialRepair
        | RpcMethod::ForgeProbe => payload.about_tokens(),
        RpcMethod::AlertsTest => payload.webhook().map(|name| Call::AlertsTest { name }),
        RpcMethod::ContainersList
        | RpcMethod::ContainerStart
        | RpcMethod::ContainerStop
        | RpcMethod::ContainerRestart
        | RpcMethod::ContainerDelete
        | RpcMethod::VolumeDelete => payload.about_containers().map(Call::Container),
        RpcMethod::ConfigGet => Ok(Call::ConfigGet),
        RpcMethod::ConfigValidate => payload.text_to_check(),
        RpcMethod::ConfigEdit => payload.read().and_then(config_edit::change).ok_or(NEEDS_CHANGE),
        RpcMethod::Doctor => Ok(Call::Doctor {
            check_tokens: payload.read::<DoctorRequest>().and_then(|asked| asked.check_tokens) == Some(true),
        }),
        _ => payload.about_library().map(Call::Library),
    };
    call.map(Decoded::Call)
}

struct Payload<'a> {
    request: &'a RpcRequest,
    log: &'a Log,
}

impl Payload<'_> {
    fn read<T: DeserializeOwned>(&self) -> Option<T> {
        let payload = self.request.payload.as_ref()?;
        serde_json::from_slice(payload.document())
            .inspect_err(|error| {
                let method = self.request.method.as_str();
                self.log.warn(
                    "daemon",
                    &format!("rejected malformed {method} payload: {}", describe(error)),
                );
            })
            .ok()
    }

    /// Wrong parameters are no reason to read every repository.
    fn repositories(&self) -> Result<Call, Undecodable> {
        let every = || Ok(ToolchainsInspectRequest::default());
        let asked = self.request.payload.as_ref();
        let asked = asked.map_or_else(every, |_| self.read().ok_or(NEEDS_REPOSITORY));
        asked.map(Call::ToolchainsInspect)
    }

    /// Wrong parameters are no reason to check another text than the client meant.
    fn text_to_check(&self) -> Result<Call, Undecodable> {
        if self.request.payload.is_none() {
            return Ok(Call::ConfigValidate { text: None });
        }
        self.read()
            .map(|asked: ConfigValidateRequest| Call::ConfigValidate { text: asked.text })
            .ok_or(NEEDS_TEXT)
    }

    fn instance(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: VmDeleteRequest| asked.id).ok_or(NEEDS_ID)
    }

    fn task(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: TaskNameRequest| asked.name).ok_or(NEEDS_NAME)
    }

    fn account_token(&self) -> Result<Call, Undecodable> {
        self.read()
            .map(|swap: AccountTokenReplaceRequest| Call::ReplaceAccountToken {
                account: swap.account,
                token: swap.token,
            })
            .ok_or(NEEDS_ACCOUNT)
    }

    fn webhook(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: AlertsTestRequest| asked.name).ok_or(NEEDS_NAME)
    }

    fn run(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: TaskRunIdRequest| asked.id).ok_or(NEEDS_ID)
    }

    fn job(&self) -> Result<String, Undecodable> {
        self.read().map(|job: QueuedJobRequest| job.id).ok_or(NEEDS_ID)
    }

    fn status(&self) -> Call {
        Call::Status {
            include_usage: self.read::<StatusRequest>().is_none_or(|asked| asked.include_usage),
        }
    }

    fn workflow(&self) -> Result<Call, Undecodable> {
        let asked = self
            .read()
            .map(|asked: WorkflowReadRequest| Call::WorkflowRead { path: asked.path });
        asked.ok_or(NEEDS_PATH)
    }

    /// What the `task_*` methods ask, and `workflow_read`.
    fn about_tasks(&self) -> Result<Call, Undecodable> {
        match &self.request.method {
            RpcMethod::TaskDetail => self.task().map(|name| Call::TaskDetail { name }),
            RpcMethod::TaskRun => self.task().map(|name| Call::TaskRun { name }),
            RpcMethod::TaskLog => self.run().map(|id| Call::TaskLog { id }),
            RpcMethod::WorkflowRead => self.workflow(),
            RpcMethod::TaskCancel => self.run().map(|id| Call::TaskCancel { id }),
            RpcMethod::TaskSetEnabled => self.read().map(set_enabled).ok_or(NEEDS_SWITCH),
            RpcMethod::TaskSave => self.read().map(task::save).map(Call::TaskSave).ok_or(NEEDS_TASK),
            RpcMethod::TaskPreview => self.read().map(task::preview).map(Call::TaskPreview).ok_or(NEEDS_TASK),
            RpcMethod::TaskCheck => self.read().map(task::check).map(Call::TaskCheck).ok_or(NEEDS_TASK),
            RpcMethod::TaskCheckReport => self.run().map(|id| Call::TaskCheckReport { id }),
            RpcMethod::TaskAnalyze => self
                .read()
                .map(|asked: TaskAnalyzeRequest| Call::TaskAnalyze { path: asked.path })
                .ok_or(NEEDS_PATH),
            _ => Ok(Call::TaskList),
        }
    }

    /// What the `credential_*` methods ask, and `forge_probe`.
    fn about_tokens(&self) -> Result<Call, Undecodable> {
        match &self.request.method {
            RpcMethod::CredentialSet => self.credential(),
            RpcMethod::CredentialDelete => self
                .read()
                .and_then(|asked: CredentialDeleteRequest| {
                    owner(asked.forge.as_ref(), asked.name.as_deref(), asked.webhook.as_deref())
                })
                .map(|owner| Call::CredentialDelete { owner })
                .ok_or(NEEDS_OWNER),
            RpcMethod::CredentialRepair => Ok(Call::CredentialRepair),
            RpcMethod::ForgeProbe => self.read().and_then(target).map(Call::ForgeProbe).ok_or(NEEDS_TARGET),
            _ => Ok(Call::CredentialStatus),
        }
    }

    fn permission(&self) -> Result<Call, Undecodable> {
        self.read()
            .map(|asked: AllowOwnUserSandboxRequest| Call::AllowOwnUserSandbox {
                is_allowed: asked.allowed,
            })
            .ok_or(NEEDS_PERMISSION)
    }

    fn credential(&self) -> Result<Call, Undecodable> {
        self.read()
            .and_then(|asked: CredentialSetRequest| {
                let owner = owner(asked.forge.as_ref(), asked.name.as_deref(), asked.webhook.as_deref())?;
                Some(Call::CredentialSet {
                    owner,
                    token: asked.token,
                })
            })
            .ok_or(NEEDS_OWNER_AND_TOKEN)
    }

    fn nothing(&self) -> Result<(), Undecodable> {
        self.read().map(|EtaStoreRequest {}| ()).ok_or(NEEDS_NOTHING)
    }

    fn event(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: HealingEventRequest| asked.id).ok_or(NEEDS_ID)
    }

    fn forge(&self) -> Result<ForgeId, Undecodable> {
        self.read()
            .map(|asked: ForgeJobsRequest| asked.forge)
            .filter(|forge| !matches!(forge, ForgeId::Unknown(_)))
            .ok_or(NEEDS_FORGE)
    }

    /// The two methods from before accounts had names swap the token of the account named like the forge.
    fn token_of(&self, forge: &ForgeId) -> Result<Call, Undecodable> {
        self.read()
            .map(|swap: GiteaTokenReplaceRequest| Call::ReplaceAccountToken {
                account: forge.as_str().to_owned(),
                token: swap.token,
            })
            .ok_or(NEEDS_TOKEN)
    }
}

fn set_enabled(asked: TaskEnabledRequest) -> Call {
    Call::TaskSetEnabled {
        name: asked.name,
        is_enabled: asked.enabled,
    }
}

fn pin_image(asked: PinImageRequest) -> Call {
    Call::PinImage {
        reference: asked.reference,
    }
}

fn target(asked: ForgeProbeRequest) -> Option<ProbeTarget> {
    // An empty field of a form says as much as none.
    let text = |text: Option<String>| text.map(|text| text.trim().to_owned()).filter(|text| !text.is_empty());
    Some(ProbeTarget {
        forge: kinhin_domain::ForgeId::from_raw(asked.forge.as_str())?,
        name: AccountName::new(&asked.name).ok()?,
        scope: text(asked.scope).unwrap_or_default(),
        instance: text(asked.instance),
        allow_insecure_http: asked.allow_insecure_http.unwrap_or_default(),
        token: asked.token,
    })
}

/// Whose token a client means: that of an account or of a webhook, not both.
fn owner(forge: Option<&ForgeId>, name: Option<&str>, webhook: Option<&str>) -> Option<TokenOwner> {
    match (forge, name, webhook) {
        (Some(forge), Some(name), None) => Some(TokenOwner::Account {
            forge: kinhin_domain::ForgeId::from_raw(forge.as_str())?,
            name: AccountName::new(name).ok()?,
        }),
        (None, None, Some(webhook)) => TokenOwner::webhook(webhook),
        _ => None,
    }
}

/// Swift does not decode a value it does not know. The schema's types keep it, for a client that reads a newer daemon.
fn is_known(options: &BenchmarkOptions) -> bool {
    !matches!(options.intensity, BenchmarkOptionsIntensity::Unknown(_))
        && !options
            .suites
            .iter()
            .any(|suite| matches!(suite, BenchmarkOptionsSuite::Unknown(_)))
        && !options
            .runtimes
            .iter()
            .flatten()
            .any(|runtime| matches!(runtime, RuntimeId::Unknown(_)))
}
