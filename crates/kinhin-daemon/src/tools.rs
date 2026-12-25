//! What runs jobs on this machine, for the setup wizard and the page about the runtimes. `SetupStatusComputer.swift`,
//! `RuntimeInstaller.swift`, `HostRequirements.swift` and `MacToolsModel.swift`, for what this engine can use.
//!
//! [`Survey`] holds what was found, and its methods turn it into the answers without asking anything. What nobody could
//! find out is never shown as fine: it has a `problem`.
//!
//! Docker is a tool everywhere, and Apple's `container` and Tart on a Mac. Jobs on the machine itself need none before the
//! first one: `kinhin setup repair host-agent` and the healing install the runner agent.

mod container;
mod install;
mod linux_docker;
mod options;
mod tart;

use std::iter::once;
use std::path::{Path, PathBuf};

use kinhin_config::Docker;
use kinhin_domain::{HostFacts, RuntimeHealth};
use kinhin_schema::rpc::{
    RunnerImage, RunnerImageState, RuntimeId, RuntimeToolHealth, RuntimeToolStatus, RuntimesStatusReply,
    SetupStatusReply, SetupToolState, SetupToolStatus,
};

pub(crate) use container::ContainerSurvey;
pub use install::{FindProgram, InstallableTool, Installation, ToolInstallError, ToolInstaller};
pub use linux_docker::{LinuxDockerPlan, LinuxDockerSteps, LinuxHost};
pub(crate) use options::{container_blocked, tart_blocked};
pub(crate) use tart::TartSurvey;

use crate::doctor::{availability, image_problem};
use crate::{DockerFindings, ImageFound};

/// Where Homebrew on Apple silicon has everything it installs.
const HOMEBREW: &str = "/opt/homebrew";

/// Which programs are on this machine, and where.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Programs {
    /// The `docker` command.
    pub docker: Option<PathBuf>,
    /// Docker Desktop on a Mac, which has to run for that command to work.
    pub docker_app: Option<PathBuf>,
    /// Homebrew.
    pub homebrew: Option<PathBuf>,
}

/// How a tool is for the wizard, and what is wrong with it. `blocked` is why it cannot be installed here.
fn setup_state(health: Option<&RuntimeHealth>, blocked: Option<String>) -> (SetupToolState, Option<String>) {
    match (health, blocked) {
        (Some(RuntimeHealth::Ready), _) => (SetupToolState::Installed, None),
        (Some(RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why)), _) => {
            (SetupToolState::Stopped, Some(why.clone()))
        }
        (Some(RuntimeHealth::Missing { .. }) | None, Some(why)) => (SetupToolState::Unsupported, Some(why)),
        (Some(RuntimeHealth::Missing { .. }) | None, None) => (SetupToolState::Missing, None),
    }
}

/// The same for the page about the runtimes.
fn tool_health(health: Option<&RuntimeHealth>) -> (RuntimeToolHealth, Option<String>) {
    match health {
        Some(RuntimeHealth::Ready) => (RuntimeToolHealth::Ready, None),
        Some(RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why)) => {
            (RuntimeToolHealth::Broken, Some(why.clone()))
        }
        Some(RuntimeHealth::Missing { .. }) | None => (RuntimeToolHealth::Missing, None),
    }
}

fn shown(path: &Path) -> String {
    path.display().to_string()
}

/// Where the program at `path` came from, if that is known.
fn source(path: Option<&Path>) -> Option<String> {
    path.filter(|path| path.starts_with(HOMEBREW))
        .map(|_| "Homebrew".to_owned())
}

/// Everything that was looked at.
pub(crate) struct Survey {
    pub(crate) host: HostFacts,
    pub(crate) programs: Programs,
    /// `docker:`, or what it would be.
    pub(crate) docker: Docker,
    /// The labels of its runners, as far as the config says them.
    pub(crate) labels: Vec<String>,
    pub(crate) found: DockerFindings,
    /// Apple's `container`, on a Mac.
    pub(crate) container: Option<ContainerSurvey>,
    /// Tart, on a Mac.
    pub(crate) tart: Option<TartSurvey>,
}

impl Survey {
    pub(crate) fn setup(&self) -> SetupStatusReply {
        let (state, problem) = setup_state(self.found.health.as_ref(), self.blocked());
        let tool = SetupToolStatus {
            image: self.image(),
            options: options::docker(&self.host),
            problem,
            runtime: RuntimeId::Docker,
            state,
        };
        SetupStatusReply {
            homebrew: self.programs.homebrew.is_some(),
            tools: once(tool)
                .chain(self.container.as_ref().map(ContainerSurvey::setup))
                .chain(self.tart.as_ref().map(TartSurvey::setup))
                .collect(),
        }
    }

    pub(crate) fn runtimes(&self) -> RuntimesStatusReply {
        let (health, problem) = tool_health(self.found.health.as_ref());
        let image = self.image();
        let built_images = match image.state {
            RunnerImageState::Ready => Some(vec![image.name.clone()]),
            RunnerImageState::Missing => Some(Vec::new()),
            RunnerImageState::Unclear | RunnerImageState::Unknown(_) => None,
        };
        let path = self.programs.docker.as_deref();
        let tool = RuntimeToolStatus {
            app_path: self.programs.docker_app.as_deref().map(shown),
            blocked: self.blocked(),
            built_images,
            health,
            image,
            install_options: options::docker(&self.host),
            labels: self.labels.clone(),
            path: path.map(shown),
            problem,
            runtime: RuntimeId::Docker,
            source: source(path),
        };
        RuntimesStatusReply {
            homebrew: self.programs.homebrew.is_some(),
            tools: once(tool)
                .chain(self.container.as_ref().map(ContainerSurvey::runtime))
                .chain(self.tart.as_ref().map(TartSurvey::runtime))
                .collect(),
        }
    }

    /// Why Docker cannot be installed here.
    fn blocked(&self) -> Option<String> {
        availability(self.host.os, self.host.memory_gb, self.programs.docker.is_some()).reason
    }

    /// The image of the runners.
    fn image(&self) -> RunnerImage {
        let problem = image_problem(&self.docker, self.found.image.as_ref());
        let state = match (&self.found.image, &problem) {
            (Some(ImageFound::Yes(_)), None) => RunnerImageState::Ready,
            // One for another processor is of no use.
            (Some(ImageFound::Yes(_) | ImageFound::No), _) => RunnerImageState::Missing,
            (Some(ImageFound::Unknown(_)) | None, _) => RunnerImageState::Unclear,
        };
        RunnerImage {
            name: self.docker.image.clone(),
            problem,
            state,
        }
    }
}

#[cfg(test)]
mod tests;
