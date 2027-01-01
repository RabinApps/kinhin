//! Making a runner container.

use kinhin_domain::{
    CacheAccess, InstanceId, InstanceSize, IsolationMode, LinuxPlatform, RepoRoute, Runtime, RuntimeError,
};
use tokio_util::sync::CancellationToken;

use super::{AppleContainerRuntime, ApplePool, COMMAND_TIMEOUT, strict_refusal};
use crate::tool::Tool;
use crate::{ContainerNetworks, Error, firewall, hardening};

/// Keeps the container up. The runner starts in it later.
const IDLE_SCRIPT: &str = "while true; do sleep 3600; done";

impl AppleContainerRuntime {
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
        let pool = self.pool(route)?;
        let is_strict = route.isolation.mode == IsolationMode::Strict;
        // Before anything starts.
        if let Some(reason) = strict_refusal(pool.docker, &pool.flags).filter(|_| is_strict) {
            return Err(Error::StrictRefused(reason).into());
        }
        let tool = self.tool()?;
        self.require_root()?;
        if let Some(problem) = self.wrong_root(&tool, cancel).await {
            return Err(Error::Storage(problem).into());
        }
        if self.has_container(id, true, cancel).await? {
            let text = "container already exists; starting it (recovery)";
            self.services.log.info(id.as_str(), text);
            let start = tool.command(["start", id.as_str()], COMMAND_TIMEOUT);
            let result = tool.run(&start, cancel).await?;
            tool.require(result, format!("container: starting container {id}"))?;
        } else {
            self.run_new(&tool, pool, id, route, &[], cancel).await?;
        }
        if is_strict {
            // Also after a start: it says nothing about how the container was made.
            self.check_firewall(&tool, id, cancel).await?;
        }
        Ok(())
    }

    /// `volumes` are what follows each `--volume`.
    pub(super) async fn run_new(
        &self,
        tool: &Tool,
        pool: &ApplePool,
        id: &InstanceId,
        route: &RepoRoute,
        volumes: &[String],
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if route.cache_access() != CacheAccess::Off {
            return Err(Error::CacheUnsupported(id.clone()).into());
        }
        let ApplePool { image, platform, .. } = pool;
        let InstanceSize { cpus, memory_gb } = route.size_or(pool.cpus, pool.memory_gb);
        let platform = match platform {
            LinuxPlatform::Arm64 => String::new(),
            LinuxPlatform::Amd64 => format!(", {}", platform.as_str()),
        };
        let text = format!("starting Linux container from {image} ({cpus} vCPU, {memory_gb} GB{platform})");
        self.services.log.info(id.as_str(), &text);
        // Before the container: without its firewall and its own network a strict one does not start.
        let mut strict = if route.isolation.mode == IsolationMode::Strict {
            let mut flags = firewall::init_flags(tool, &self.firewall, &self.host, cancel).await?;
            let network = ContainerNetworks::new(tool.clone()).create(id, cancel).await?;
            flags.extend(["--network".to_owned(), network]);
            flags
        } else {
            Vec::new()
        };
        let has_network = !strict.is_empty();
        strict.extend(
            volumes
                .iter()
                .flat_map(|volume| ["--volume".to_owned(), volume.clone()]),
        );
        let command = tool.command(run_arguments(pool, id, route, &strict), COMMAND_TIMEOUT);
        let result = tool.run(&command, cancel).await;
        let what = format!("container: starting a container from {image}");
        let started = result.and_then(|result| tool.require(result, what));
        if started.is_err() && has_network {
            self.remove_network(tool, id).await;
        }
        started.map(drop)
    }

    /// The network of a container that did not start. One that this cannot remove (a half-made container holds it) is left
    /// to the teardown and the sweep.
    async fn remove_network(&self, tool: &Tool, id: &InstanceId) {
        let networks = ContainerNetworks::new(tool.clone());
        // Also after a cancellation.
        if let Err(error) = networks.remove(id, &CancellationToken::new()).await {
            let text = format!("removing its network failed: {error}");
            self.services.log.warn(id.as_str(), &text);
        }
    }

    /// Checks the firewall of the running container. One that it does not hold in is removed: nothing of a job may run
    /// there.
    pub(super) async fn check_firewall(
        &self,
        tool: &Tool,
        id: &InstanceId,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let checked = firewall::check_init(tool, &self.host, id, cancel).await;
        if checked.is_err()
            && let Err(error) = self.teardown(id).await
        {
            let text = format!("removing the container its firewall does not hold in failed: {error}");
            self.services.log.warn(id.as_str(), &text);
        }
        checked
    }
}

/// The arguments of `container run`, in Swift's order. `strict` are those that only a strict container has.
fn run_arguments(pool: &ApplePool, id: &InstanceId, route: &RepoRoute, strict: &[String]) -> Vec<String> {
    let size = route.size_or(pool.cpus, pool.memory_gb);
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
    ];
    // The other one is what a Mac runs anyway.
    if pool.platform == LinuxPlatform::Amd64 {
        arguments.extend(["--platform", pool.platform.as_str()]);
    }
    if pool.docker {
        // `dockerd` needs them for its iptables chains and to remount `/proc/sys`.
        arguments.extend(["--cap-add", "ALL"]);
    }
    arguments.extend(pool.flags.iter().map(String::as_str));
    if route.runner_sandbox {
        arguments.extend(["--cap-add", "SYS_ADMIN"]);
    }
    if route.isolation.harden_containers && !pool.docker {
        arguments.extend(hardening::capability_flags());
    }
    arguments.extend(strict.iter().map(String::as_str));
    // `--rm`: a container that stops (a crash, a kill) removes itself.
    arguments.extend(["--rm", &pool.image, "/bin/bash", "-lc", IDLE_SCRIPT]);
    arguments.into_iter().map(str::to_owned).collect()
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use kinhin_domain::{InstanceNaming, IsolationPolicy, JobOrigin};

    use super::*;

    const HARDENED: &str = "--cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER --cap-add FSETID \
        --cap-add KILL --cap-add SETGID --cap-add SETUID --cap-add NET_BIND_SERVICE";

    fn arguments(pool: &ApplePool, mode: IsolationMode, sandbox: bool, strict: &[String]) -> String {
        let id = InstanceNaming::default().instance_id("kinhin-abc").unwrap();
        let route = RepoRoute {
            isolation: IsolationPolicy::new(mode, true, JobOrigin::Trusted),
            runner_sandbox: sandbox,
            ..RepoRoute::new("acme/web", "tahoe-base", true, Duration::from_secs(30))
        };
        let mut arguments = run_arguments(pool, &id, &route, strict);
        assert_eq!(arguments.pop().unwrap(), "while true; do sleep 3600; done");
        arguments.join(" ")
    }

    // AppleContainerRuntimeTests.testProvisionRunsDetachedWithResourceLimits, AppleContainerDockerFlagsTests,
    // ContainerPlatformRunTests and IsolationRuntimeTests, whole and in order.
    #[test]
    fn the_arguments_are_swifts() {
        let plain = ApplePool {
            cpus: 3,
            memory_gb: 6,
            ..ApplePool::new("ghcr.io/acme/ci", LinuxPlatform::Arm64)
        };
        let docker = ApplePool {
            docker: true,
            platform: LinuxPlatform::Amd64,
            flags: ["--shm-size", "1g"].map(str::to_owned).into(),
            ..plain.clone()
        };
        let strict = ["--dns", "1.1.1.1"].map(str::to_owned);
        let (shared, off) = (IsolationMode::Shared, IsolationMode::Off);
        let start = "run --detach --name kinhin-abc --cpus 3 --memory 6144M";
        let end = "--rm ghcr.io/acme/ci /bin/bash -lc";
        assert_eq!(arguments(&plain, shared, false, &[]), format!("{start} {end}"));
        assert_eq!(
            arguments(&plain, off, true, &[]),
            format!("{start} --cap-add SYS_ADMIN {end}")
        );
        let docker_flags = "--platform linux/amd64 --cap-add ALL --shm-size 1g";
        assert_eq!(
            arguments(&docker, shared, false, &[]),
            format!("{start} {docker_flags} {end}")
        );
        assert_eq!(
            arguments(&plain, IsolationMode::Strict, false, &strict),
            format!("{start} {HARDENED} --dns 1.1.1.1 {end}")
        );
    }
}
