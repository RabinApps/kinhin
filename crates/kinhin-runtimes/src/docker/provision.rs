//! Making a runner container.

use std::path::PathBuf;

use kinhin_domain::{CacheAccess, HostOs, InstanceId, InstanceSize, IsolationMode, RepoRoute, RuntimeError};
use tokio_util::sync::CancellationToken;

use super::{COMMAND_TIMEOUT, DockerRuntime, DockerSettings, windows};
use crate::tool::Tool;
use crate::{ContainerSandbox, Error, firewall, hardening};

/// Why `isolation: strict` starts no Windows container. Each has a kernel of its own, but the firewall of strict
/// containers is for Linux.
pub const WINDOWS_CONTAINERS_NOT_STRICT: &str =
    "kinhin has no firewall for Windows containers yet, so a job could reach this PC and its network";

/// Stops a fork bomb in one job from starving the host.
const PIDS_LIMIT: &str = "4096";
/// Keeps the container up. The runner starts in it later.
const IDLE_SCRIPT: &str = "while true; do sleep 3600; done";

impl DockerRuntime {
    /// Starts the container of `id`, or the one that exists already (recovery). A strict one comes back only when its
    /// firewall holds.
    pub(super) async fn provision_container(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if route.outside_runner {
            return self.provision_outside(id, route, cancel).await;
        }
        let is_strict = route.isolation.mode == IsolationMode::Strict;
        // Before anything starts: a container without its limits would run a job on the kernel the user asked to avoid.
        if is_strict {
            self.require_strict_support()?;
        }
        let tool = self.tool()?;
        let (arguments, what) = if self.has_container(id, true, cancel).await? {
            let text = "container already exists; starting it (recovery)";
            self.services.log.info(id.as_str(), text);
            let start = vec!["start".to_owned(), id.to_string()];
            (start, format!("docker: starting container {id}"))
        } else {
            if route.cache_access() != CacheAccess::Off {
                return Err(Error::CacheUnsupported(id.clone()).into());
            }
            let DockerSettings { image, platform, .. } = &self.settings;
            let InstanceSize { cpus, memory_gb } = self.settings.size_for(route);
            let kind = if platform.is_windows() { "Windows" } else { "Linux" };
            let platform = platform.as_str();
            let text = format!("starting {kind} container from {image} ({cpus} vCPU, {memory_gb} GB, {platform})");
            self.services.log.info(id.as_str(), &text);
            let run = if self.settings.platform.is_windows() {
                windows::run_arguments(&self.settings, id, route)
            } else {
                run_arguments(&self.settings, id, route, &[])
            };
            (run, format!("docker: starting a container from {image}"))
        };
        let timeout = if self.settings.platform.is_windows() {
            windows::START_TIMEOUT
        } else {
            COMMAND_TIMEOUT
        };
        let result = tool.run(&tool.command(arguments, timeout), cancel).await?;
        tool.require(result, what)?;
        if is_strict {
            // Also after a start: its new network namespace has none of the rules.
            self.enforce_firewall(&tool, id, cancel).await?;
        }
        Ok(())
    }

    /// Loads and checks the firewall of the running container. One that it does not hold in is removed: nothing of a job
    /// may run there.
    pub(super) async fn enforce_firewall(
        &self,
        tool: &Tool,
        id: &InstanceId,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let enforced = firewall::enforce(tool, &self.firewall, &self.host, id, cancel).await;
        if enforced.is_err()
            && let Err(error) = self.remove_container(id).await
        {
            let text = format!("removing the container its firewall does not hold in failed: {error}");
            self.services.log.warn(id.as_str(), &text);
        }
        enforced
    }

    pub(super) fn require_strict_support(&self) -> Result<(), Error> {
        if self.settings.platform.is_windows() {
            return Err(Error::StrictRefused(WINDOWS_CONTAINERS_NOT_STRICT.to_owned()));
        }
        if !self.settings.accepts_shared_kernel {
            refuse_shared_kernel(self.host.os)?;
        }
        match self.settings.sandbox {
            Some(sandbox) if !self.has_sandbox(sandbox) => Err(Error::SandboxMissing(sandbox)),
            _ => Ok(()),
        }
    }

    /// Whether this host has the sandbox's binary.
    #[must_use]
    pub fn has_sandbox(&self, sandbox: ContainerSandbox) -> bool {
        let extra = [PathBuf::from(sandbox.extra_directory())];
        self.find(sandbox.runtime_name(), None, &extra).is_some()
    }
}

/// Strict containers need a kernel that other jobs do not share. Docker on macOS and Windows runs them all in one VM.
fn refuse_shared_kernel(os: HostOs) -> Result<(), Error> {
    match os {
        HostOs::Linux => Ok(()),
        HostOs::MacOs => Err(Error::StrictRefused(
            "the Docker runtime on macOS puts every runner in one shared VM".to_owned(),
        )),
        HostOs::Windows => Err(Error::StrictRefused(
            "the Docker runtime on Windows puts every runner in one shared VM".to_owned(),
        )),
    }
}

/// The arguments of `docker run` for a Linux container, in Swift's order. `runner_sandbox` adds none: what it needs would weaken a container on
/// a shared kernel, so the registration script refuses there instead. `mounts` are those of a step.
pub(super) fn run_arguments(
    settings: &DockerSettings,
    id: &InstanceId,
    route: &RepoRoute,
    mounts: &[String],
) -> Vec<String> {
    let size = settings.size_for(route);
    let cpus = size.cpus.to_string();
    let memory = format!("{}M", u64::from(size.memory_gb) * 1024);
    let mut arguments = vec![
        "run",
        "--detach",
        "--name",
        id.as_str(),
        "--cpus",
        &cpus,
        "--memory",
        &memory,
        "--platform",
        settings.platform.as_str(),
        "--pids-limit",
        PIDS_LIMIT,
    ];
    let is_strict = route.isolation.mode == IsolationMode::Strict;
    if let Some(sandbox) = settings.sandbox.filter(|_| is_strict) {
        arguments.extend(["--runtime", sandbox.runtime_name()]);
    }
    if route.isolation.harden_containers {
        arguments.extend(hardening::docker_flags());
    }
    if is_strict {
        arguments.extend(firewall::run_flags());
    }
    arguments.extend(mounts.iter().flat_map(|mount| ["--mount", mount]));
    // `--rm`: a container that stops (a crash, a kill) removes itself.
    arguments.extend(["--rm", &settings.image, "/bin/bash", "-lc", IDLE_SCRIPT]);
    arguments.into_iter().map(str::to_owned).collect()
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use kinhin_domain::{InstanceNaming, IsolationPolicy, JobOrigin, LinuxPlatform};

    use super::*;

    const HARDENED: &str = "--cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER --cap-add FSETID \
        --cap-add KILL --cap-add SETGID --cap-add SETUID --cap-add NET_BIND_SERVICE --security-opt no-new-privileges \
        --dns 1.1.1.1 --dns 1.0.0.1";

    /// DockerRuntimeTests.testProvisionRunsDetachedWithResourceLimits, DockerPlatformTests.testProvisionPinsTheConfiguredPlatform,
    /// `IsolationRuntimeTests` and `ContainerSandboxTests`, whole and in order.
    #[test]
    fn the_arguments_are_swifts() {
        let id = InstanceNaming::default().instance_id("kinhin-abc").unwrap();
        let arm = DockerSettings::new("ghcr.io/acme/ci", LinuxPlatform::Arm64);
        let large = DockerSettings {
            cpus: 3,
            memory_gb: 6,
            ..DockerSettings::new("ci", LinuxPlatform::Amd64)
        };
        let gvisor = DockerSettings {
            sandbox: Some(ContainerSandbox::GVisor),
            ..arm.clone()
        };
        let (shared, strict, off) = (IsolationMode::Shared, IsolationMode::Strict, IsolationMode::Off);
        let small = "--cpus 2 --memory 4096M --platform linux/arm64 --pids-limit 4096";
        for (settings, mode, flags) in [
            (&arm, shared, small.to_owned()),
            (&arm, off, small.to_owned()),
            (&arm, strict, format!("{small} {HARDENED}")),
            (&gvisor, shared, small.to_owned()),
            (&gvisor, strict, format!("{small} --runtime runsc {HARDENED}")),
            (
                &large,
                shared,
                "--cpus 3 --memory 6144M --platform linux/amd64 --pids-limit 4096".to_owned(),
            ),
        ] {
            let route = RepoRoute {
                isolation: IsolationPolicy::new(mode, true, JobOrigin::Trusted),
                ..RepoRoute::new("acme/web", "tahoe-base", true, Duration::from_secs(30))
            };
            let start = format!(
                "run --detach --name kinhin-abc {flags} --rm {} /bin/bash -lc",
                settings.image
            );
            let mut expected: Vec<_> = start.split(' ').collect();
            expected.push("while true; do sleep 3600; done");
            assert_eq!(run_arguments(settings, &id, &route, &[]), expected);
        }
    }

    // StrictRefusalTests
    #[test]
    fn only_a_linux_host_gives_strict_containers_a_kernel_of_their_own() {
        assert!(refuse_shared_kernel(HostOs::Linux).is_ok());
        for (os, name) in [(HostOs::MacOs, "macOS"), (HostOs::Windows, "Windows")] {
            assert_eq!(
                refuse_shared_kernel(os).unwrap_err().to_string(),
                format!(
                    "isolation: strict refuses this: the Docker runtime on {name} puts every runner in one shared VM. \
                     Remove it, or set isolation: shared for the repositories that need it (docs/isolation.md)"
                )
            );
        }
    }
}
