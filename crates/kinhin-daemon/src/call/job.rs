//! Long work on this machine, as a client asks for it.

use kinhin_domain::RuntimeId;
use kinhin_features::video::BuildOptions;
use kinhin_schema::rpc::{
    JobCancelRequest, JobStartRequest, JobStatusRequest, MachineJobKind, SandboxPart as AskedPart,
};

use super::Call;
use super::library;
use crate::library::{SaveAsked, UseAsked};
use crate::{InstallableTool, ResetScope, SandboxPart};

/// Work on this machine that takes longer than a call may. It says what to do by names that the daemon knows, never by an
/// address. Only what [`RunCommand`](Self::RunCommand) runs is the client's own, and that never leaves its sandbox. Only
/// [`TestWorkflow`](Self::TestWorkflow) and [`MakeVideo`](Self::MakeVideo) name a path. What they find there runs in
/// containers: those of a workflow get a copy, and that of a video can only read the folder.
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
    /// Builds a video of a project, in a container.
    MakeVideo {
        /// The absolute path of the project's folder.
        repository: String,
        /// Which video, and how.
        options: Box<BuildOptions>,
    },
    /// Saves an image of the config in the image library.
    SaveLibraryImage(Box<SaveAsked>),
    /// Sets up a recipe of the image library on this machine.
    UseLibraryImage {
        /// Which one, and how.
        asked: Box<UseAsked>,
        /// Whether to make the image right away.
        build: bool,
        /// What `library_use_plan` answered. When something else would happen by now, nothing does.
        confirmation: String,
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
        MachineJobKind::MakeVideo => MachineJob::MakeVideo {
            repository: asked.repository?,
            options: Box::new(BuildOptions {
                fast: asked.fast == Some(true),
                ..BuildOptions::of(&asked.video?)
            }),
        },
        MachineJobKind::SaveLibraryImage => library::save(asked.save?)?,
        MachineJobKind::UseLibraryImage => library::use_image(asked.r#use?)?,
        // Its options are those of `bench_start`.
        MachineJobKind::Benchmark => MachineJob::Unknown(asked.kind.as_str().to_owned()),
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
