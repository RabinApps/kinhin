//! What runs jobs on this machine, for the setup wizard and the page about the runtimes. `SetupStatusComputer.swift`,
//! `RuntimeInstaller.swift`, `HostRequirements.swift` and `MacToolsModel.swift`, for what this engine can use.
//!
//! [`Survey`] holds what was found, and its methods turn it into the answers without asking anything. What nobody could
//! find out is never shown as fine: it has a `problem`.
//!
//! Docker is the only tool. Jobs on the machine itself need none before the first one: `kinhin setup repair host-agent`
//! and the healing install the runner agent.

mod options;

use std::path::{Path, PathBuf};

use kinhin_config::Docker;
use kinhin_domain::{HostFacts, RuntimeHealth};
use kinhin_schema::rpc::{
    RunnerImage, RunnerImageState, RuntimeId, RuntimeToolHealth, RuntimeToolStatus, RuntimesStatusReply,
    SetupStatusReply, SetupToolState, SetupToolStatus,
};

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

/// Everything that was looked at.
pub(crate) struct Survey {
    pub(crate) host: HostFacts,
    pub(crate) programs: Programs,
    /// `docker:`, or what it would be.
    pub(crate) docker: Docker,
    /// The labels of its runners, as far as the config says them.
    pub(crate) labels: Vec<String>,
    pub(crate) found: DockerFindings,
}

impl Survey {
    pub(crate) fn setup(&self) -> SetupStatusReply {
        let blocked = self.blocked();
        let (state, problem) = match (&self.found.health, blocked) {
            (Some(RuntimeHealth::Ready), _) => (SetupToolState::Installed, None),
            (Some(RuntimeHealth::Broken(why)), _) => (SetupToolState::Stopped, Some(why.clone())),
            (Some(RuntimeHealth::Missing { .. }) | None, Some(why)) => (SetupToolState::Unsupported, Some(why)),
            (Some(RuntimeHealth::Missing { .. }) | None, None) => (SetupToolState::Missing, None),
        };
        let tool = SetupToolStatus {
            image: self.image(),
            options: options::docker(&self.host),
            problem,
            runtime: RuntimeId::Docker,
            state,
        };
        SetupStatusReply {
            homebrew: self.programs.homebrew.is_some(),
            tools: vec![tool],
        }
    }

    pub(crate) fn runtimes(&self) -> RuntimesStatusReply {
        let (health, problem) = match &self.found.health {
            Some(RuntimeHealth::Ready) => (RuntimeToolHealth::Ready, None),
            Some(RuntimeHealth::Broken(why)) => (RuntimeToolHealth::Broken, Some(why.clone())),
            Some(RuntimeHealth::Missing { .. }) | None => (RuntimeToolHealth::Missing, None),
        };
        let image = self.image();
        let built_images = match image.state {
            RunnerImageState::Ready => Some(vec![image.name.clone()]),
            RunnerImageState::Missing => Some(Vec::new()),
            RunnerImageState::Unclear | RunnerImageState::Unknown(_) => None,
        };
        let shown = |path: &Path| path.display().to_string();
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
            source: path
                .filter(|path| path.starts_with(HOMEBREW))
                .map(|_| "Homebrew".to_owned()),
        };
        RuntimesStatusReply {
            homebrew: self.programs.homebrew.is_some(),
            tools: vec![tool],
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
