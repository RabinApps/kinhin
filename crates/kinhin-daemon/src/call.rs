//! Requests as typed calls. The parameters are those of `Daemon+Requests.swift`, and the hints for wrong ones those of
//! `Daemon+Handler.swift`.

mod config_edit;

use std::time::Duration;

use kinhin_core::log::Log;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    AccountTokenReplaceRequest, BenchStatusRequest, BenchmarkOptions, BenchmarkOptionsIntensity, BenchmarkOptionsSuite,
    ConfigValidateRequest, DoctorRequest, EtaStoreRequest, ForgeId, ForgeJobsRequest, GiteaTokenReplaceRequest,
    HealingEventRequest, PipelineLogRequest, QueuedJobRequest, RpcMethod, RpcRequest, RuntimeId, StatusRequest,
    TokenReplaceRequest, VmDeleteRequest,
};
use serde::de::DeserializeOwned;

use crate::wire::describe;

pub use config_edit::ConfigChange;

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
    /// Cancels the tasks that are running. It does not wait its turn behind the changes.
    CancelTasks,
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
    /// Answers a `DoctorReply`.
    Doctor {
        /// Whether to ask the forges about the tokens.
        check_tokens: bool,
    },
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
const NEEDS_JOB: Undecodable = Undecodable::Payload(r#"expected {"id": "...", "jobID": "..."}"#);
const NEEDS_FORGE: Undecodable = Undecodable::Payload(r#"expected {"forge": "github"}"#);
const NEEDS_PAT: Undecodable = Undecodable::Payload(r#"expected {"pat": "..."}"#);
const NEEDS_TOKEN: Undecodable = Undecodable::Payload(r#"expected {"token": "..."}"#);
const NEEDS_ACCOUNT: Undecodable = Undecodable::Payload(r#"expected {"account": "...", "token": "..."}"#);
const NEEDS_TEXT: Undecodable = Undecodable::Payload(r#"expected {"text": "..."}"#);
const NEEDS_CHANGE: Undecodable =
    Undecodable::Payload(r#"expected {"revision": "...", "edits": [...]} or {"revision": "...", "text": "..."}"#);
/// The `eta_*` methods have no parameters yet, but Swift wants to see that.
const NEEDS_NOTHING: Undecodable = Undecodable::Payload("expected {}");
const NEEDS_OPTIONS: Undecodable = Undecodable::Payload("expected benchmark options");

/// Reads the parameters of `request`. It logs why wrong ones are, but never what they hold. Optional ones that are wrong
/// count as left out.
pub(crate) fn decode(request: &RpcRequest, log: &Log) -> Result<Decoded, Undecodable> {
    let payload = Payload { request, log };
    let run_id = || payload.read::<BenchStatusRequest>().and_then(|asked| asked.run_id);
    let call = match &request.method {
        RpcMethod::Ping => return Ok(Decoded::Ping),
        RpcMethod::Logs => return Ok(Decoded::Logs),
        RpcMethod::Status => Ok(Call::Status {
            include_usage: payload.read::<StatusRequest>().is_none_or(|asked| asked.include_usage),
        }),
        RpcMethod::Start => Ok(Call::Start),
        RpcMethod::Stop => Ok(Call::Stop),
        RpcMethod::Pause => Ok(Call::Pause),
        RpcMethod::Resume => Ok(Call::Resume),
        RpcMethod::Drain => Ok(Call::Drain { lease: DRAIN_LEASE }),
        RpcMethod::Undrain => Ok(Call::Undrain),
        RpcMethod::CancelTasks => Ok(Call::CancelTasks),
        RpcMethod::DeleteVm => payload.instance().map(|id| Call::DeleteVm { id }),
        RpcMethod::PipelineDetail => payload.instance().map(|id| Call::PipelineDetail { id }),
        RpcMethod::PipelineLog => payload.read().map(Call::PipelineLog).ok_or(NEEDS_JOB),
        RpcMethod::RequeueQueuedJobs => payload.forge().map(|forge| Call::RequeueQueuedJobs { forge }),
        RpcMethod::SkipQueuedJobs => payload.forge().map(|forge| Call::SkipQueuedJobs { forge }),
        RpcMethod::PinQueuedJob => payload.read().map(Call::PinQueuedJob).ok_or(NEEDS_ID),
        RpcMethod::UnpinQueuedJob => payload
            .read()
            .map(|job: QueuedJobRequest| Call::UnpinQueuedJob { id: job.id })
            .ok_or(NEEDS_ID),
        RpcMethod::ReplaceToken => payload
            .read()
            .map(|swap: TokenReplaceRequest| Call::ReplaceToken { token: swap.pat })
            .ok_or(NEEDS_PAT),
        RpcMethod::ReplaceGiteaToken => payload.token_of(&ForgeId::Gitea),
        RpcMethod::ReplaceForgejoToken => payload.token_of(&ForgeId::Forgejo),
        RpcMethod::ReplaceAccountToken => payload
            .read()
            .map(|swap: AccountTokenReplaceRequest| Call::ReplaceAccountToken {
                account: swap.account,
                token: swap.token,
            })
            .ok_or(NEEDS_ACCOUNT),
        RpcMethod::ReloadConfig => Ok(Call::ReloadConfig),
        RpcMethod::BenchStart => payload
            .read()
            .filter(is_known)
            .map(Call::BenchStart)
            .ok_or(NEEDS_OPTIONS),
        RpcMethod::BenchStatus => Ok(Call::BenchStatus { run_id: run_id() }),
        RpcMethod::BenchCancel => Ok(Call::BenchCancel { run_id: run_id() }),
        RpcMethod::HealingStatus => Ok(Call::HealingStatus),
        RpcMethod::HealingApprove => payload.event().map(|id| Call::HealingApprove { id }),
        RpcMethod::HealingDismiss => payload.event().map(|id| Call::HealingDismiss { id }),
        RpcMethod::TelemetryStatus => Ok(Call::TelemetryStatus),
        RpcMethod::EtaStatus => Ok(Call::EtaStatus),
        RpcMethod::EtaClear => payload.nothing().map(|()| Call::EtaClear),
        RpcMethod::EtaRebuild => payload.nothing().map(|()| Call::EtaRebuild),
        RpcMethod::HostInfo => Ok(Call::HostInfo),
        RpcMethod::ConfigGet => Ok(Call::ConfigGet),
        // Wrong parameters are no reason to check another text than the client meant.
        RpcMethod::ConfigValidate if request.payload.is_some() => payload
            .read()
            .map(|asked: ConfigValidateRequest| Call::ConfigValidate { text: asked.text })
            .ok_or(NEEDS_TEXT),
        RpcMethod::ConfigValidate => Ok(Call::ConfigValidate { text: None }),
        RpcMethod::ConfigEdit => payload.read().and_then(config_edit::change).ok_or(NEEDS_CHANGE),
        RpcMethod::Doctor => Ok(Call::Doctor {
            check_tokens: payload.read::<DoctorRequest>().and_then(|asked| asked.check_tokens) == Some(true),
        }),
        RpcMethod::Unknown(_) => Err(Undecodable::Method),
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

    fn instance(&self) -> Result<String, Undecodable> {
        self.read().map(|asked: VmDeleteRequest| asked.id).ok_or(NEEDS_ID)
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
