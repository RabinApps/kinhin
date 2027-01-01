//! Instances whose runner stays on this Mac, in a sandbox of its own, and gets a new VM for each step.
//! `TartRuntime+OutsideRunner.swift`, and the part of `TartStepEnvironment.swift` that is about VMs; `kinhin-outside` does
//! the rest.

use std::net::Ipv4Addr;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, InstanceSize, RepoRoute, RuntimeError, StepEnvironmentKind};
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use super::ssh::PLAIN;
use crate::outside::{Outside, OutsidePlan, OutsideSteps, outside_runner, step_route};
use crate::tool::Tool;

const UNSERVED: &str = "kinhin runs strict Bitbucket steps in Tart VMs only once that has passed a live run against \
                        Bitbucket";
/// A step gets no time to go on writing.
const AT_ONCE: [&str; 2] = ["--timeout", "1"];

impl TartRuntime {
    /// With runners that stay outside the VMs. Without them there are none.
    #[must_use]
    pub fn with_outside(self, outside: OutsideSteps) -> Self {
        Self {
            outside: Outside::new(outside),
            ..self
        }
    }

    /// Checks what a runner outside needs, and writes down what its steps are to run in. Nothing is cloned or started here.
    pub(super) async fn provision_outside(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let unavailable = |reason: &str| outside_runner(id, reason);
        let outside = self.outside.served().ok_or_else(|| unavailable(UNSERVED))?;
        let tart = self.tool()?;
        self.require_home()?;
        if let Some(missing) = outside.runners.missing_prerequisite().await {
            return Err(unavailable(&missing));
        }
        let image = &route.image;
        self.swaps.pass(image, cancel).await?;
        // Else the first step would find out, and fail. The clone gets one from a registry.
        if !image.contains('/') && !self.missing_images(&[image]).await?.is_empty() {
            let reason = format!("there is no image '{image}': kinhin image prepare");
            return Err(unavailable(&reason));
        }
        let InstanceSize { cpus, memory_gb } = route.size_or(self.settings.cpus, self.settings.memory_gb);
        let plan = OutsidePlan {
            environment: StepEnvironmentKind::TartVm,
            image: image.clone(),
            cpus,
            memory_gb,
            disk_gb: self.settings.disk_gb,
            reserve_disk_gb: outside.reserve_disk_gb,
            boot_timeout: route.boot_timeout,
            tool: tart.program().to_owned(),
            tart_home: self.settings.tart_home.clone(),
            platform: None,
            sandbox: None,
        };
        outside.runners.prepare(id, &plan).await
    }

    /// Makes the VM of a step under the name of `id` from `image`, and gives it its size. It does not run yet. Nothing
    /// connects to it later without its pinned host key.
    ///
    /// # Errors
    /// The image is missing, or there is such a VM already: nothing of a step may be left for the next.
    pub async fn prepare_step(
        &self,
        id: &InstanceId,
        image: &str,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.pins.require(id);
        let vms = self.vms(cancel).await?;
        self.clone_from(image, id, &vms, cancel).await?;
        self.resize(id, self.size(), cancel).await
    }

    /// Starts the VM of a step on the network of a `strict` one, with `shares`, each a name and a folder of this Mac, and
    /// returns its address once its host key is pinned.
    ///
    /// # Errors
    /// It does not start, or it does not tell its host key. The VM can be there still.
    pub async fn start_step(
        &self,
        id: &InstanceId,
        shares: &[(String, String)],
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Ipv4Addr, RuntimeError> {
        let (tart, network) = (self.tool()?, self.network(&step_route("").isolation)?);
        let shares: Vec<_> = shares
            .iter()
            .flat_map(|(name, folder)| ["--dir".to_owned(), format!("{name}:{folder}")])
            .collect();
        self.boot(tart.program(), id, &network, &shares, cancel).await?;
        self.await_pinned(id, timeout, cancel).await
    }

    /// The command that runs `script` in the VM of a step, over SSH with its pinned host key.
    ///
    /// # Errors
    /// The host key is not pinned.
    pub fn step_command(
        &self,
        id: &InstanceId,
        address: Ipv4Addr,
        script: &str,
        timeout: Duration,
    ) -> Result<(Tool, Command), RuntimeError> {
        self.ssh(id, Some(&address.to_string()), &PLAIN, script, timeout)
    }

    /// Stops the VM of a step at once and removes it. One that is not there is fine.
    ///
    /// # Errors
    /// It may still be there.
    pub async fn remove_step(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.remove_vm(id, &AT_ONCE).await
    }
}
