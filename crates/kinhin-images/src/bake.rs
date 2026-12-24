//! One bake: a scratch container, the scripts in it, and the image that it becomes.
//!
//! The scripts go over standard input. The one with the `kinhin-toolchain` command alone has 256 KB, twice what Linux
//! takes as one argument, and the user's may hold a token, which an argument would show to everyone.

use std::time::Duration;

use kinhin_bootstrap::container::image_prerequisites_script;
use kinhin_bootstrap::toolchains::{ToolchainsInstall, helper_install_script};
use kinhin_core::command::{Command, TIMED_OUT};
use kinhin_core::host::ARCH;
use kinhin_domain::{LinuxPlatform, RuntimeError, Secret, ShellResult};
use kinhin_runtimes::Tool;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::registry::{Reference, is_digest};
use crate::script::ProvisionScript;
use crate::{DockerBake, ImageError};

const COMPONENT: &str = "docker-image";
/// How long a command may take that only asks or changes something small.
const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);
/// How often the new container is asked whether it runs, with a pause of 2 seconds after each.
const READY_ATTEMPTS: u32 = 60;
const READY_PAUSE: Duration = Duration::from_secs(2);
/// The command of every image kinhin makes, as Swift's scratch container has it. Nothing starts it, but it tells these
/// images from others.
pub(crate) const IDLE_COMMAND: &str = r#"["/bin/sh","-c","while true; do sleep 3600; done"]"#;
/// Runs a script that comes over standard input as a whole, so that nothing in it reads the rest of itself.
const RUN_SCRIPT: &str = r#"eval "$(cat)""#;
/// Runs the user's script from a file, as its first line may ask for another shell's rules and `$0` be of use.
const RUN_USER_SCRIPT: &str = "set -euo pipefail\n\
    cat > /tmp/kinhin-provision.sh\n\
    bash /tmp/kinhin-provision.sh </dev/null\n\
    rm -f /tmp/kinhin-provision.sh";
/// The most of a script's output that goes to the log.
const LOGGED_OUTPUT: usize = 400;

/// Everything one bake needs.
pub(crate) struct Bake<'a> {
    pub(crate) tool: &'a Tool,
    pub(crate) order: &'a DockerBake,
    pub(crate) agents: &'a [String],
    pub(crate) provision: Option<&'a ProvisionScript>,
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
        let log = &self.tool.services().log;
        self.start(cancel).await?;
        self.await_ready(cancel).await?;
        let digest = self.base_digest(cancel).await?;
        self.require_apt(cancel).await?;

        log.info(COMPONENT, "installing runner agents");
        let mut scripts = vec![image_prerequisites_script()];
        scripts.extend(self.agents.iter().cloned());
        scripts.push(helper_install_script());
        self.script("", RUN_SCRIPT, scripts.join("\n\n").into_bytes(), cancel)
            .await?;

        if let Some(toolchains) = &self.order.toolchains {
            let install = ToolchainsInstall::new(toolchains);
            let skipped = install.skipped.len();
            log.info(
                COMPONENT,
                &format!("installing managed toolchains ({skipped} macOS-only entries skipped)"),
            );
            let what = "managed toolchain install failed: ";
            let output = self
                .script(what, RUN_SCRIPT, install.script.into_bytes(), cancel)
                .await?;
            self.log_output("managed toolchain output", &output);
        }
        if let Some(script) = self.provision {
            log.info(
                COMPONENT,
                &format!("running user provision script: {}", script.path.display()),
            );
            let what = "user provision script failed: ";
            let output = self.script(what, RUN_USER_SCRIPT, script.text.clone(), cancel).await?;
            self.log_output("provision script output", &output);
        }
        self.commit(cancel).await?;
        Ok(digest)
    }

    /// Starts the container. It ends by itself when kinhin is killed and cannot remove it.
    async fn start(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let DockerBake { platform, .. } = self.order;
        let log = &self.tool.services().log;
        let base = self.order.base.argument();
        log.info(COMPONENT, &format!("starting scratch container from {base}"));
        if *platform != LinuxPlatform::native(ARCH) {
            log.warn(COMPONENT, LinuxPlatform::EMULATION_NOTICE);
        }
        // One hour more than the steps can take together.
        let lifetime = format!("sleep {}", self.order.step_timeout.as_secs() * 5 + 3600);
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
        let result = self.docker(arguments, self.order.step_timeout, cancel).await?;
        if result.succeeded() {
            return Ok(());
        }
        // Docker writes its progress first; the last line is the reason.
        let reason = if result.exit_code == TIMED_OUT {
            self.failure(&result)
        } else {
            let stderr = self.tool.services().redactor.tail(&result.stderr, 500);
            let last = stderr.lines().rfind(|line| !line.trim().is_empty());
            last.unwrap_or("no error output").to_owned()
        };
        Err(provisioning(format!(
            "could not start a container from '{base}': {reason}"
        )))
    }

    async fn await_ready(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        for _ in 0..READY_ATTEMPTS {
            let result = self.docker(["exec", &self.scratch, "/bin/true"], COMMAND_TIMEOUT, cancel);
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
        Err(provisioning(format!(
            "'{}' isn't Debian/Ubuntu-based — kinhin's install scripts need apt-get. Pick a Debian or Ubuntu base image.",
            self.order.base.argument()
        )))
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
        let arguments = ["exec", "-i", &self.scratch, "/bin/bash", "-lc", command];
        let command = Command {
            input: Some(Secret::new(script)),
            ..self.tool.command(arguments, self.order.step_timeout)
        };
        let result = self.tool.run(&command, cancel).await?;
        if result.succeeded() {
            return Ok(result.stdout);
        }
        Err(provisioning(format!("{what}{}", self.failure(&result))))
    }

    /// Gives the image its name, and removes the one that had it before.
    async fn commit(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let target = self.order.target.as_str();
        let log = &self.tool.services().log;
        log.info(COMPONENT, &format!("committing target image {target}"));
        let before = self.image_id(target, cancel).await?;
        let idle = format!("CMD {IDLE_COMMAND}");
        let arguments = ["commit", "--change", &idle, &self.scratch, target];
        let result = self.docker(arguments, self.order.step_timeout, cancel).await?;
        if !result.succeeded() {
            return Err(provisioning(format!("docker commit failed: {}", self.failure(&result))));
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
        if found.is_ok_and(|found| found.stdout.trim() == format!("0 {IDLE_COMMAND}")) {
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

    /// Why a step failed. One that ran out of time says how to allow more: Docker says only that it was cancelled.
    fn failure(&self, result: &ShellResult) -> String {
        let excerpt = self.tool.excerpt(result);
        if result.exit_code != TIMED_OUT {
            return excerpt;
        }
        let said = if result.stderr.is_empty() {
            String::new()
        } else {
            format!(" ({excerpt})")
        };
        format!(
            "timed out after {}; allow more with `image_bake_timeout:` in the config or `kinhin image prepare \
             --timeout`{said}",
            duration(self.order.step_timeout)
        )
    }

    fn log_output(&self, what: &str, output: &str) {
        let services = self.tool.services();
        let tail = services.redactor.tail(output.trim(), LOGGED_OUTPUT);
        if !tail.is_empty() {
            services.log.info(COMPONENT, &format!("{what} (tail): {tail}"));
        }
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

/// As the config writes it: `45m`.
fn duration(time: Duration) -> String {
    let seconds = time.as_secs();
    let units = [("d", 86_400), ("h", 3600), ("m", 60)];
    let unit = units
        .iter()
        .find(|(_, size)| seconds >= *size && seconds.is_multiple_of(*size));
    unit.map_or_else(
        || format!("{seconds}s"),
        |(unit, size)| format!("{}{unit}", seconds / size),
    )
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

    // TaskDuration.format
    #[test]
    fn a_limit_reads_as_in_the_config() {
        let times = [90, 60, 2700, 7200, 86_400].map(|seconds| duration(Duration::from_secs(seconds)));
        assert_eq!(times, ["90s", "1m", "45m", "2h", "1d"]);
    }
}
