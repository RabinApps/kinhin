//! One bake: a scratch container, the scripts in it, and the image that it becomes.
//!
//! The scripts go over standard input. The one with the `kinhin-toolchain` command alone has 256 KB, twice what Linux
//! takes as one argument, and the user's may hold a token, which an argument would show to everyone.

mod add;
mod windows;

use std::time::Duration;

use kinhin_core::command::{Command, TIMED_OUT};
use kinhin_core::host::ARCH;
use kinhin_domain::{LinuxPlatform, RuntimeError, Secret, ShellResult};
use kinhin_runtimes::Tool;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::linux::{PROVISION_FAILED, Scripts, TOOLCHAINS_FAILED, toolchains_notice};
use crate::registry::{Reference, is_digest};
use crate::step::{failure, log_output};
use crate::{BaseImage, DockerBake, ImageError};

pub(crate) const COMPONENT: &str = "docker-image";
/// How long a command may take that only asks or changes something small.
const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);
/// How often the new container is asked whether it runs, with a pause of 2 seconds after each.
const READY_ATTEMPTS: u32 = 60;
const READY_PAUSE: Duration = Duration::from_secs(2);
/// The command of every image kinhin makes, as Swift's scratch container has it. Nothing starts it, but it tells these
/// images from others.
pub(crate) const IDLE_COMMAND: &str = r#"["/bin/sh","-c","while true; do sleep 3600; done"]"#;
/// The same in an image for Windows.
pub(crate) const WINDOWS_IDLE_COMMAND: &str =
    r#"["powershell","-NoLogo","-NoProfile","-Command","while ($true) { Start-Sleep -Seconds 3600 }"]"#;

/// Whether `command`, that of an image as Docker shows it, says that kinhin made the image.
pub(crate) fn is_idle_command(command: &str) -> bool {
    [IDLE_COMMAND, WINDOWS_IDLE_COMMAND].contains(&command)
}

/// Runs a script that comes over standard input as a whole, so that nothing in it reads the rest of itself.
const RUN_SCRIPT: &str = r#"eval "$(cat)""#;
/// Runs the user's script from a file, as its first line may ask for another shell's rules and `$0` be of use.
const RUN_USER_SCRIPT: &str = "set -euo pipefail\n\
    cat > /tmp/kinhin-provision.sh\n\
    bash /tmp/kinhin-provision.sh </dev/null\n\
    rm -f /tmp/kinhin-provision.sh";

/// Everything one bake needs.
pub(crate) struct Bake<'a> {
    pub(crate) tool: &'a Tool,
    pub(crate) order: &'a DockerBake,
    pub(crate) scripts: Scripts,
    /// The name of the container.
    pub(crate) scratch: String,
}

impl Bake<'_> {
    /// Makes the image. Returns the version of the base, if it is known.
    pub(crate) async fn run(&self, cancel: &CancellationToken) -> Result<Option<String>, ImageError> {
        let made = self.make(cancel).await;
        // Also after a failed start: the daemon may still create a container that nobody waits for.
        self.remove_scratch().await;
        let log = &self.tool.services().log;
        match &made {
            Ok(_) => log.info(
                COMPONENT,
                &format!("prepared docker image '{}' is ready", self.order.target),
            ),
            Err(error) if error.is_cancelled() => {
                let text = "bake cancelled — scratch container removed; the previous image was not modified";
                log.info(COMPONENT, text);
            }
            Err(_) => {}
        }
        made
    }

    async fn make(&self, cancel: &CancellationToken) -> Result<Option<String>, ImageError> {
        if self.order.platform.is_windows() {
            return self.make_for_windows(cancel).await;
        }
        let log = &self.tool.services().log;
        self.start(&self.order.base, cancel).await?;
        self.await_ready(cancel).await?;
        let digest = self.base_digest(cancel).await?;
        self.require_apt(cancel).await?;

        log.info(COMPONENT, "installing runner agents");
        let Scripts { install, provision, .. } = &self.scripts;
        self.script("", RUN_SCRIPT, install.clone().into_bytes(), cancel)
            .await?;

        self.install_toolchains(cancel).await?;
        if let Some(script) = provision {
            log.info(
                COMPONENT,
                &format!("running user provision script: {}", script.path.display()),
            );
            let text = script.text.clone();
            let output = self.script(PROVISION_FAILED, RUN_USER_SCRIPT, text, cancel).await?;
            log_output(self.tool.services(), COMPONENT, "provision script output", &output);
        }
        self.commit(&[format!("CMD {IDLE_COMMAND}")], cancel).await?;
        Ok(digest)
    }

    async fn install_toolchains(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let Some(toolchains) = &self.scripts.toolchains else {
            return Ok(());
        };
        let log = &self.tool.services().log;
        log.info(COMPONENT, &toolchains_notice(toolchains));
        let script = toolchains.script.clone().into_bytes();
        let output = self.script(TOOLCHAINS_FAILED, RUN_SCRIPT, script, cancel).await?;
        log_output(self.tool.services(), COMPONENT, "managed toolchain output", &output);
        Ok(())
    }

    /// Starts the container from `base`. It ends by itself when kinhin is killed and cannot remove it.
    async fn start(&self, base: &BaseImage, cancel: &CancellationToken) -> Result<(), ImageError> {
        let DockerBake { platform, .. } = self.order;
        let log = &self.tool.services().log;
        let base = base.argument();
        log.info(COMPONENT, &format!("starting scratch container from {base}"));
        if *platform != LinuxPlatform::native(ARCH).into() {
            log.warn(COMPONENT, LinuxPlatform::EMULATION_NOTICE);
        }
        let lifetime = format!("sleep {}", self.lifetime());
        let arguments = [
            "run",
            "--detach",
            "--rm",
            "--platform",
            platform.as_str(),
            // What tools download goes into a volume of its own, which is no part of the image.
            "--mount",
            "type=volume,target=/var/kinhin-cache",
            "--user",
            "root",
            // None, also in the image: it would get the command of the runners as arguments. `docker commit` cannot
            // take one back.
            "--entrypoint",
            "",
            "--name",
            &self.scratch,
            &base,
            "/bin/sh",
            "-c",
            &lifetime,
        ];
        self.run_scratch(arguments, &base, cancel).await
    }

    async fn run_scratch<'a>(
        &self,
        arguments: impl IntoIterator<Item = &'a str>,
        base: &str,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let result = self.docker(arguments, self.order.step_timeout, cancel).await?;
        if result.succeeded() {
            return Ok(());
        }
        // Docker writes its progress first; the last line is the reason.
        let reason = if result.exit_code == TIMED_OUT {
            failure(self.tool.services(), &result, self.order.step_timeout)
        } else {
            let stderr = self.tool.services().redactor.tail(&result.stderr, 500);
            let last = stderr.lines().rfind(|line| !line.trim().is_empty());
            last.unwrap_or("no error output").to_owned()
        };
        Err(provisioning(format!(
            "could not start a container from '{base}': {reason}"
        )))
    }

    /// In seconds: one hour more than the steps can take together.
    const fn lifetime(&self) -> u64 {
        self.order.step_timeout.as_secs() * 5 + 3600
    }

    async fn await_ready(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let nothing = if self.order.platform.is_windows() {
            &["cmd", "/c", "exit"][..]
        } else {
            &["/bin/true"]
        };
        for _ in 0..READY_ATTEMPTS {
            let arguments = ["exec", &self.scratch].into_iter().chain(nothing.iter().copied());
            let result = self.docker(arguments, COMMAND_TIMEOUT, cancel);
            if result.await?.succeeded() {
                return Ok(());
            }
            let slept = cancel.run_until_cancelled(sleep(READY_PAUSE)).await;
            slept.ok_or(RuntimeError::Cancelled)?;
        }
        let waited = READY_PAUSE.saturating_mul(READY_ATTEMPTS).as_secs();
        let text = format!("scratch container never became ready for exec within {waited}s");
        Err(provisioning(text))
    }

    /// Says so now, not after a long download.
    async fn require_apt(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let arguments = ["exec", &self.scratch, "/bin/sh", "-c", "command -v apt-get"];
        if self.docker(arguments, COMMAND_TIMEOUT, cancel).await?.succeeded() {
            return Ok(());
        }
        Err(provisioning(self.order.not_debian()))
    }

    /// The version of the base that the container was started from: the one that was asked for, or what Docker noted when
    /// it downloaded it. An image that was built here has none.
    async fn base_digest(&self, cancel: &CancellationToken) -> Result<Option<String>, ImageError> {
        let base = &self.order.base;
        if base.digest.is_some() {
            return Ok(base.digest.clone());
        }
        let arguments = ["image", "inspect", "--format", "{{json .RepoDigests}}", &base.reference];
        let result = self.docker(arguments, COMMAND_TIMEOUT, cancel).await?;
        Ok(digest_of(&base.reference, &result.stdout))
    }

    /// Runs `script` in the container, by way of `command`. `what` begins the error.
    async fn script(
        &self,
        what: &str,
        command: &str,
        script: Vec<u8>,
        cancel: &CancellationToken,
    ) -> Result<String, ImageError> {
        self.exec(what, ["/bin/bash", "-lc", command], Secret::new(script), cancel)
            .await
    }

    /// Runs `shell` in the container with this `input`.
    async fn exec<'a>(
        &'a self,
        what: &str,
        shell: impl IntoIterator<Item = &'a str>,
        input: Secret<Vec<u8>>,
        cancel: &CancellationToken,
    ) -> Result<String, ImageError> {
        let arguments = ["exec", "-i", &self.scratch].into_iter().chain(shell);
        let command = Command {
            input: Some(input),
            ..self.tool.command(arguments, self.order.step_timeout)
        };
        let result = self.tool.run(&command, cancel).await?;
        if result.succeeded() {
            return Ok(result.stdout);
        }
        Err(provisioning(format!(
            "{what}{}",
            failure(self.tool.services(), &result, self.order.step_timeout)
        )))
    }

    /// Makes the image with these `changes` to its settings and gives it its name. The one that had it before is removed.
    async fn commit(&self, changes: &[String], cancel: &CancellationToken) -> Result<(), ImageError> {
        let target = self.order.target.as_str();
        let log = &self.tool.services().log;
        log.info(COMPONENT, &format!("committing target image {target}"));
        let before = self.image_id(target, cancel).await?;
        let changes = changes.iter().flat_map(|change| ["--change", change]);
        let arguments = ["commit"].into_iter().chain(changes).chain([&*self.scratch, target]);
        let result = self.docker(arguments, self.order.step_timeout, cancel).await?;
        if !result.succeeded() {
            return Err(provisioning(format!(
                "docker commit failed: {}",
                failure(self.tool.services(), &result, self.order.step_timeout)
            )));
        }
        if let Some(before) = before {
            self.remove_replaced(&before).await;
        }
        Ok(())
    }

    async fn image_id(&self, image: &str, cancel: &CancellationToken) -> Result<Option<String>, ImageError> {
        let arguments = ["image", "inspect", "--format", "{{.Id}}", image];
        let result = self.docker(arguments, COMMAND_TIMEOUT, cancel).await?;
        let id = Some(result.stdout.trim().to_owned());
        Ok(id.filter(|id| result.succeeded() && is_digest(id)))
    }

    /// Removes the image `id` when kinhin made it and it has no name left. Each is several GB, and nobody would find it.
    /// The new image is finished, so nothing here is a failure, and a cancellation comes too late.
    async fn remove_replaced(&self, id: &str) {
        let cancel = CancellationToken::new();
        let format = "{{len .RepoTags}} {{json .Config.Cmd}}";
        let arguments = ["image", "inspect", "--format", format, id];
        let found = self.docker(arguments, COMMAND_TIMEOUT, &cancel).await;
        let is_unnamed = |found: ShellResult| {
            let command = found.stdout.trim().strip_prefix("0 ");
            command.is_some_and(is_idle_command)
        };
        if found.is_ok_and(is_unnamed) {
            // Without --force: Docker keeps an image that a container still runs on.
            let removed = self.docker(["image", "rm", id], COMMAND_TIMEOUT, &cancel).await;
            if !removed.is_ok_and(|removed| removed.succeeded()) {
                let text = "the image from before is still in use; `docker image prune` removes it later";
                self.tool.services().log.info(COMPONENT, text);
            }
        }
    }

    async fn remove_scratch(&self) {
        let arguments = ["rm", "--force", "--volumes", &self.scratch];
        // Not the caller's token: a cancelled bake must not leave its container.
        let removed = self.docker(arguments, COMMAND_TIMEOUT, &CancellationToken::new()).await;
        let why = match removed {
            Ok(result) if result.succeeded() || result.stderr.to_lowercase().contains("no such container") => return,
            Ok(result) => self.tool.excerpt(&result),
            Err(error) => error.to_string(),
        };
        let text = format!("removing scratch container {} failed: {why}", self.scratch);
        self.tool.services().log.warn(COMPONENT, &text);
    }

    async fn docker<'a>(
        &self,
        arguments: impl IntoIterator<Item = &'a str>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.tool.run(&self.tool.command(arguments, timeout), cancel).await
    }
}

const fn provisioning(why: String) -> ImageError {
    ImageError::Provisioning(why)
}

/// The digest under which the repository of `reference` has this image. `listed` is a JSON list of `repository@digest`.
fn digest_of(reference: &str, listed: &str) -> Option<String> {
    let wanted = Reference::parse(reference).ok()?;
    let listed: Vec<String> = serde_json::from_str(listed).ok()?;
    let mut digests = listed.iter().filter_map(|entry| {
        let (name, digest) = entry.split_once('@')?;
        let is_same = Reference::parse(name)
            .is_ok_and(|found| (found.host, found.repository) == (wanted.host.clone(), wanted.repository.clone()));
        (is_same && is_digest(digest)).then(|| digest.to_owned())
    });
    digests.next()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_version_of_a_base_is_that_of_its_own_repository() {
        let digest = format!("sha256:{}", "a".repeat(64));
        let listed = format!(r#"["me/copy@sha256:bb","ubuntu","ubuntu@latest","ubuntu@{digest}"]"#);
        assert_eq!(digest_of("docker.io/library/ubuntu:24.04", &listed), Some(digest));
        assert_eq!(digest_of("debian:13", &listed), None);
        assert_eq!(digest_of("ubuntu:24.04", "null"), None);
        assert_eq!(digest_of("ubuntu@sha256:aa", &listed), None);
    }
}
