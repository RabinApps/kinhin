//! Long work on this machine, as a client asks for it.

use kinhin_domain::RuntimeId;
use kinhin_schema::rpc::{JobCancelRequest, JobStartRequest, JobStatusRequest, MachineJobKind};

use super::Call;
use crate::InstallableTool;

/// Work on this machine that takes longer than a call may. It says what to do by names that the daemon knows, never by a
/// command, a path or an address.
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
        MachineJobKind::Unknown(_) => return None,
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
