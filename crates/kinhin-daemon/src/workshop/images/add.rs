//! Tools for an image that is there and for the instances of it that run. The production half of `ToolchainAdd+Host.swift`.

use std::time::Duration;

use kinhin_domain::{InstanceId, ShellResult, ToolchainsConfig, VmRecord};
use kinhin_images::{ImageError, TartBake};
use kinhin_runtimes::OwnerExecError;
use tokio_util::sync::CancellationToken;

use super::Images;
use crate::toolchains::{Kind, Target};

/// The longest that one instance may take.
const LIMIT: Duration = Duration::from_mins(30);

impl Images {
    /// Whether the image does not have all of `toolchains` in these versions.
    pub(crate) async fn lacks(&self, target: &Target, toolchains: &ToolchainsConfig) -> bool {
        !self.baked.missing(&target.record_key(), toolchains).await.is_empty()
    }

    /// Installs `toolchains` on top of the image.
    pub(crate) async fn add_to(
        &self,
        target: &Target,
        toolchains: &ToolchainsConfig,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        match target.kind {
            Kind::DefaultImage | Kind::Image => {
                let bake = TartBake {
                    target: target.image.clone(),
                    // The size of the VM, its limit and its network are those of every image.
                    ..self.vm.clone()
                };
                self.tart()?.add(&bake, toolchains, cancel).await
            }
            Kind::ContainerSection | Kind::ContainerPools(_) => {
                let bake = self.container_bake(&target.image);
                self.apple()?.add(&bake.linux, toolchains, cancel).await
            }
            Kind::Docker => self.docker().add(&self.bake, toolchains, cancel).await,
        }
    }

    /// Runs `script` in an instance of the image as the user that the image belongs to. The error says why it did not run.
    pub(crate) async fn run_in(
        &self,
        target: &Target,
        id: &InstanceId,
        record: &VmRecord,
        script: &str,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, String> {
        match target.kind {
            Kind::DefaultImage | Kind::Image => {
                let tart = self.tart().map_err(|error| error.to_string())?;
                let (ip, is_shared) = (record.ip.as_deref(), record.shares_guest());
                let ran = tart.exec_as_owner(id, ip, is_shared, script, LIMIT, cancel).await;
                ran.map_err(|error| match error {
                    OwnerExecError::Runtime(error) => error.to_string(),
                    unreachable => {
                        format!("{unreachable}; it gets the tools when it is replaced from the updated image")
                    }
                })
            }
            Kind::ContainerSection | Kind::ContainerPools(_) => {
                let apple = self.apple().map_err(|error| error.to_string())?;
                let ran = apple.exec_as_owner(id, script, LIMIT, cancel).await;
                ran.map_err(|error| error.to_string())
            }
            Kind::Docker => {
                let ran = self.docker().exec_as_owner(id, script, LIMIT, cancel).await;
                ran.map_err(|error| error.to_string())
            }
        }
    }
}
