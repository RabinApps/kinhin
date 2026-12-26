//! Whether Docker can run containers, and what to do when it cannot. Ported from `DockerRuntime.health` and
//! `LinuxDockerHost.swift`.

use std::path::{Path, PathBuf};
use std::sync::PoisonError;
use std::time::Duration;

use kinhin_domain::{HostOs, RuntimeError, RuntimeHealth, ShellResult};
use tokio_util::sync::CancellationToken;

use super::{COMMAND_TIMEOUT, DockerRuntime, windows};
use crate::tool::Tool;

/// Asks for `linux` or `windows`: which containers the daemon runs.
const OS_TYPE: &str = "{{.OSType}}";
const VERSION_TIMEOUT: Duration = Duration::from_secs(20);

impl DockerRuntime {
    pub(super) async fn check_health(&self) -> RuntimeHealth {
        let os = self.host.os;
        let Some(program) = self.binary() else {
            return RuntimeHealth::Missing {
                tool: "docker".to_owned(),
                fix: install_advice(os).to_owned(),
            };
        };
        let tool = Tool::new(program.clone(), self.services.clone());
        // Every command fails without an answer from the daemon, whoever provides it.
        match info(&tool, "{{.ServerVersion}}").await {
            Ok(result) if is_answer(&result) && self.settings.platform.is_windows() => {
                return windows::check_container_kind(os, info(&tool, OS_TYPE).await);
            }
            Ok(result) if is_answer(&result) => return self.check_container_kind(&tool).await,
            Ok(result) if os == HostOs::Linux && is_access_denied(&result) => {
                return broken(
                    "Docker refuses this user — run `kinhin setup repair docker`, then log out of every session and back in",
                );
            }
            Ok(_) => {}
            Err(error) => self
                .services
                .log
                .warn("docker", &format!("daemon probe failed: {error}")),
        }
        if os == HostOs::Linux && self.is_podman(&tool, program).await {
            return broken("the docker command here is Podman's stand-in, which kinhin does not support");
        }
        broken(start_advice(os))
    }

    /// Docker Desktop on Windows runs either Linux or Windows containers. Elsewhere there are only Linux ones, so nothing
    /// is asked.
    async fn check_container_kind(&self, tool: &Tool) -> RuntimeHealth {
        if self.host.os != HostOs::Windows {
            return RuntimeHealth::Ready;
        }
        match info(tool, OS_TYPE).await {
            Ok(result) if result.stdout.trim() == "linux" => RuntimeHealth::Ready,
            Ok(result) if result.succeeded() => broken(
                "Docker runs Windows containers, and kinhin needs Linux ones — choose \"Switch to Linux containers\" in \
                 Docker Desktop's menu",
            ),
            Ok(_) | Err(_) => broken(start_advice(HostOs::Windows)),
        }
    }

    /// Whether this `docker` command is Podman's stand-in, which answers with Podman's own name.
    async fn is_podman(&self, tool: &Tool, program: PathBuf) -> bool {
        if let Some(known) = self.remembered_podman(&program) {
            return known;
        }
        let command = tool.command(["--version"], VERSION_TIMEOUT);
        match tool.run(&command, &CancellationToken::new()).await {
            Ok(result) => {
                let answer = result.stdout.to_lowercase().starts_with("podman");
                if result.succeeded() {
                    *self.podman.lock().unwrap_or_else(PoisonError::into_inner) = Some((program, answer));
                }
                answer
            }
            Err(error) => {
                let text = format!("could not read the docker command's version: {error}");
                self.services.log.warn("docker", &text);
                false
            }
        }
    }

    fn remembered_podman(&self, program: &Path) -> Option<bool> {
        let remembered = self.podman.lock().unwrap_or_else(PoisonError::into_inner);
        let (of, answer) = remembered.as_ref()?;
        (of == program).then_some(*answer)
    }
}

async fn info(tool: &Tool, format: &str) -> Result<ShellResult, RuntimeError> {
    let command = tool.command(["info", "--format", format], COMMAND_TIMEOUT);
    tool.run(&command, &CancellationToken::new()).await
}

fn is_answer(result: &ShellResult) -> bool {
    result.succeeded() && !result.stdout.trim().is_empty()
}

/// Whether the daemon's own socket refused the command. An SSH host that refuses a key says "permission denied" too, and
/// the docker group would not help there.
fn is_access_denied(result: &ShellResult) -> bool {
    let said = format!("{}{}", result.stderr, result.stdout).to_lowercase();
    said.contains("permission denied") && (said.contains("docker.sock") || said.contains("unix://"))
}

pub(super) fn broken(why: &str) -> RuntimeHealth {
    RuntimeHealth::Broken(why.to_owned())
}

const fn install_advice(os: HostOs) -> &'static str {
    match os {
        HostOs::MacOs => "install Docker Desktop (or colima: brew install colima && colima start)",
        HostOs::Linux => "kinhin setup repair docker",
        HostOs::Windows => "install Docker Desktop",
    }
}

pub(super) const fn start_advice(os: HostOs) -> &'static str {
    match os {
        HostOs::MacOs => "the Docker daemon is not reachable — start Docker Desktop (or: colima start)",
        HostOs::Linux => "the Docker daemon is not reachable — start it with: sudo systemctl start docker",
        HostOs::Windows => "the Docker daemon is not reachable — start Docker Desktop",
    }
}
