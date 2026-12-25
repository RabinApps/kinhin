//! Long work on this machine, as a client asks for it.

use kinhin_domain::RuntimeId;
use kinhin_schema::rpc::{
    JobCancelRequest, JobStartRequest, JobStatusRequest, MachineJobKind, SandboxPart as AskedPart,
};

use super::Call;
use crate::{InstallableTool, ResetScope, SandboxPart};

/// Work on this machine that takes longer than a call may. It says what to do by names that the daemon knows, never by an
/// address. Only what [`RunCommand`](Self::RunCommand) runs is the client's own, and that never leaves its sandbox. Only
/// [`TestWorkflow`](Self::TestWorkflow) names a path, and what it finds there runs in containers that get a copy.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum MachineJob {
    /// Installs a tool that runs jobs, unless it is there.
    Install {
        /// What to install.
        tool: InstallableTool,
        /// One of the ways that `setup_status` offers, or the best one.
        method: Option<String>,
    },
    /// Starts the service of Apple's `container`, with a kernel for its containers.
    StartContainerService,
    /// Makes an image of the config, or makes it again.
    PrepareImage {
        /// What runs jobs from it.
        runtime: RuntimeId,
        /// Its name, or the main one of that runtime.
        image: Option<String>,
    },
    /// Installs or repairs the sandbox for tasks, as far as that takes no password.
    InstallSandbox {
        /// Which part of it.
        part: SandboxPart,
    },
    /// Runs one command in a sandbox of its own.
    RunCommand {
        /// The program and its arguments. No shell reads them.
        arguments: Vec<String>,
        /// The most seconds that it may take, or the usual ones.
        timeout: Option<i64>,
    },
    /// Deletes what kinhin keeps here, or only says what that would be.
    Reset {
        /// How much of it.
        scope: ResetScope,
        /// The word that `kinhin reset` asks for. Without it nothing is changed.
        confirmation: Option<String>,
    },
    /// Runs the jobs of a workflow file, each in a container of its own.
    TestWorkflow {
        /// The absolute path of the file.
        path: String,
        /// The only job to run, by its id or name.
        job: Option<String>,
    },
    /// Something with this name, which this version cannot do.
    Unknown(String),
}

/// How far the newest one is, from its first line.
pub(super) const NEWEST: Call = Call::JobStatus {
    id: None,
    after_line: 0,
};

/// `None` for what this version does not know, or when something is missing.
pub(super) fn start(asked: JobStartRequest) -> Option<Call> {
    let runtime = asked.runtime.and_then(|runtime| RuntimeId::from_raw(runtime.as_str()));
    let job = match asked.kind {
        MachineJobKind::Install => MachineJob::Install {
            tool: InstallableTool::of(runtime?)?,
            method: asked.method,
        },
        MachineJobKind::StartContainerService => MachineJob::StartContainerService,
        MachineJobKind::PrepareImage => MachineJob::PrepareImage {
            runtime: runtime.filter(|runtime| *runtime != RuntimeId::Host)?,
            image: asked.image,
        },
        MachineJobKind::InstallSandbox => MachineJob::InstallSandbox {
            part: match asked.part {
                None | Some(AskedPart::Engine) => SandboxPart::Engine,
                Some(AskedPart::Users) => SandboxPart::Users,
                Some(AskedPart::Unknown(_)) => return None,
            },
        },
        MachineJobKind::RunCommand => MachineJob::RunCommand {
            arguments: asked.arguments?,
            timeout: asked.timeout_seconds,
        },
        MachineJobKind::Reset => MachineJob::Reset {
            scope: ResetScope::named(&asked.scope?)?,
            confirmation: asked.confirmation,
        },
        MachineJobKind::TestWorkflow => MachineJob::TestWorkflow {
            path: asked.path?,
            job: asked.job,
        },
        MachineJobKind::Unknown(kind) => MachineJob::Unknown(kind),
    };
    Some(Call::JobStart(job))
}

pub(super) fn status(asked: JobStatusRequest) -> Call {
    Call::JobStatus {
        id: asked.id,
        after_line: asked
            .after_line
            .and_then(|line| u64::try_from(line).ok())
            .unwrap_or_default(),
    }
}

pub(super) fn cancel(asked: JobCancelRequest) -> Call {
    Call::JobCancel { id: asked.id }
}
