//! What the doctor asks Docker. The Docker parts of `SetupStatusComputer+Runtimes.swift` and `DoctorReportBuilder.swift`.

use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_config::Docker;
use kinhin_core::command::Command;
use kinhin_core::executable::{find, installer_directories};
use kinhin_domain::{Runtime, RuntimeHealth};
use kinhin_runtimes::DockerVersions;
use tokio_util::sync::CancellationToken;

use super::ThisMachine;
use super::machine::sandbox;

/// How long Docker may take to describe an image.
const INSPECT_TIMEOUT: Duration = Duration::from_mins(2);
/// How much of what Docker says goes into a message, in characters.
const EXCERPT: usize = 200;

/// Docker on this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DockerFindings {
    /// Whether its command is installed.
    pub is_installed: bool,
    /// Whether it works. `None` when the config does not use it.
    pub health: Option<RuntimeHealth>,
    /// The image of the runners. `None` when Docker does not work or is not used.
    pub image: Option<ImageFound>,
    /// Its versions, as far as it tells them.
    pub versions: Option<DockerVersions>,
    /// Whether the kernel of `docker.runtime_sandbox` is installed. `None` without that setting.
    pub has_sandbox: Option<bool>,
}

/// Whether an image is on this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ImageFound {
    /// It is, for this architecture, such as `arm64`.
    Yes(String),
    /// It is not.
    No,
    /// Docker did not say, for this reason.
    Unknown(String),
}

impl ThisMachine {
    pub(super) async fn docker_findings(&self, docker: Option<&Docker>) -> DockerFindings {
        let program = self.tool("docker", self.docker.as_deref());
        let mut findings = DockerFindings {
            is_installed: program.is_some(),
            health: None,
            image: None,
            versions: None,
            has_sandbox: None,
        };
        let Some(docker) = docker else { return findings };
        let kernel = docker.runtime_sandbox.map(sandbox);
        findings.has_sandbox = kernel.map(|kernel| self.tool(kernel.runtime_name(), None).is_some());
        let runtime = self.docker_runtime(docker);
        let health = runtime.health().await;
        if let Some(program) = program.filter(|_| health.is_ready()) {
            findings.image = Some(self.image(program, &docker.image).await);
            let versions = runtime.versions().await;
            let versions = versions.inspect_err(|error| self.log.warn("docker", &error.to_string()));
            findings.versions = versions.ok().flatten();
        }
        findings.health = Some(health);
        findings
    }

    pub(super) fn tool(&self, name: &str, configured: Option<&Path>) -> Option<PathBuf> {
        let mut extra = installer_directories(name, &self.home);
        extra.push(PathBuf::from("/opt/gvisor"));
        find(&*self.os, name, configured, self.path.as_deref(), &extra)
    }

    async fn image(&self, program: PathBuf, image: &str) -> ImageFound {
        let arguments = ["image", "inspect", "--format", "{{.Architecture}}", image];
        let command = Command {
            timeout: INSPECT_TIMEOUT,
            ..Command::new(program, arguments)
        };
        match self.runner.run(&command, &CancellationToken::new()).await {
            Ok(result) if result.succeeded() => ImageFound::Yes(result.stdout.trim().to_owned()),
            Ok(result) if result.stderr.to_lowercase().contains("no such image") => ImageFound::No,
            Ok(result) => ImageFound::Unknown(self.redactor.head(result.stderr.trim(), EXCERPT)),
            Err(error) => ImageFound::Unknown(error.to_string()),
        }
    }
}
