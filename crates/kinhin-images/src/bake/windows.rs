//! The same for Windows containers, where the scripts are for Windows PowerShell.

use kinhin_runtimes::powershell;
use tokio_util::sync::CancellationToken;

use super::{Bake, COMPONENT, WINDOWS_IDLE_COMMAND};
use crate::ImageError;
use crate::linux::PROVISION_FAILED;
use crate::step::log_output;

/// Some editors begin a script with it. PowerShell only takes it away from a file.
const BYTE_ORDER_MARK: &[u8] = b"\xef\xbb\xbf";

impl Bake<'_> {
    /// Makes the image. Returns the version of the base, if it is known.
    pub(super) async fn make_for_windows(&self, cancel: &CancellationToken) -> Result<Option<String>, ImageError> {
        let services = self.tool.services();
        self.start_windows(cancel).await?;
        self.await_ready(cancel).await?;
        let digest = self.base_digest(cancel).await?;

        services
            .log
            .info(COMPONENT, "installing Git, Node.js and runner agents");
        let (shell, input) = powershell(self.scripts.install.as_bytes());
        self.exec("", shell, input, cancel).await?;

        if let Some(script) = &self.scripts.provision {
            let text = format!("running user provision script: {}", script.path.display());
            services.log.info(COMPONENT, &text);
            let (shell, input) = powershell(script.text.strip_prefix(BYTE_ORDER_MARK).unwrap_or(&script.text));
            let output = self.exec(PROVISION_FAILED, shell, input, cancel).await?;
            log_output(services, COMPONENT, "provision script output", &output);
        }
        self.stop(cancel).await?;
        self.commit(&[format!("CMD {WINDOWS_IDLE_COMMAND}")], cancel).await?;
        Ok(digest)
    }

    /// Without `--rm`: it has to stop before it becomes an image. When kinhin is killed, it ends by itself
    /// and `docker container prune` removes it.
    async fn start_windows(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let base = self.order.base.argument();
        let log = &self.tool.services().log;
        log.info(COMPONENT, &format!("starting scratch container from {base}"));
        let lifetime = format!("Start-Sleep -Seconds {}", self.lifetime());
        let arguments = [
            "run",
            "--detach",
            "--isolation",
            "hyperv",
            // The usual gigabyte is not enough for an installer.
            "--memory",
            "4096M",
            "--platform",
            self.order.platform.as_str(),
            "--user",
            "ContainerAdministrator",
            "--entrypoint",
            "",
            "--name",
            &self.scratch,
            &base,
            "powershell",
            "-NoLogo",
            "-NoProfile",
            "-Command",
            &lifetime,
        ];
        self.run_scratch(arguments, &base, cancel).await
    }

    /// Windows writes what is still in its memory, and Docker takes no image of a container that runs.
    async fn stop(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let result = self
            .docker(["stop", &self.scratch], self.order.step_timeout, cancel)
            .await?;
        if result.succeeded() {
            return Ok(());
        }
        let why = super::failure(self.tool.services(), &result, self.order.step_timeout);
        Err(super::provisioning(format!("docker stop failed: {why}")))
    }
}
