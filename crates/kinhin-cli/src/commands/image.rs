//! `image`. `ImageCommand.swift` and `ImageUpdateCommand.swift`, for Docker.

mod installed;

use std::time::Duration;

use kinhin_config::{ImageUpdateMode, bake_timeout};
use kinhin_core::host;
use kinhin_daemon::{
    BaseImage, Candidate, DockerBake, ImageError, ImageSource, Images, Registry, UpdateStatus, Workshop,
    base_image_problem,
};
use kinhin_domain::LinuxPlatform;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::arguments::{ImageCommand, Prepare};
use crate::failure::{CANCELLED, Failure, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// How a command about images ended early.
enum Halt {
    Failed(Failure),
    /// The user asked for it. Nothing is left behind.
    Cancelled,
}

impl From<Failure> for Halt {
    fn from(failure: Failure) -> Self {
        Self::Failed(failure)
    }
}

impl From<ImageError> for Halt {
    fn from(error: ImageError) -> Self {
        if error.is_cancelled() {
            Self::Cancelled
        } else {
            Self::Failed(error.into())
        }
    }
}

/// Runs `command`. A request to end the process ends what Docker does for it, so that no container is left behind.
pub(super) async fn run(machine: Machine, command: ImageCommand, output: &mut Output) -> Result<u8, Failure> {
    let ended = machine.listen_in_terminal()?;
    let (workshop, writer) = machine.workshop()?;
    let log = workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let cancel = CancellationToken::new();
    let request = cancel.clone();
    let listening = tokio::spawn(async move {
        ended.await;
        request.cancel();
    });
    let result = carry_out(&workshop, command, &cancel, output).await;
    listening.abort();
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    match result {
        Ok(code) => Ok(code),
        Err(Halt::Failed(failure)) => Err(failure),
        Err(Halt::Cancelled) => {
            output.note("cancelled — the images are as they were");
            Ok(CANCELLED)
        }
    }
}

async fn carry_out(
    workshop: &Workshop,
    command: ImageCommand,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let images = async || workshop.images().await.map_err(Failure::from);
    match command {
        ImageCommand::Prepare(order) => prepare(&images().await?, order, cancel, output).await,
        ImageCommand::Digest { reference, named } => {
            // The command line has one of them.
            digest(&reference.or(named).unwrap_or_default(), cancel, output).await
        }
        ImageCommand::Update { apply, image, .. } => {
            update(&images().await?, image.as_deref(), apply, cancel, output).await
        }
        ImageCommand::List { json, .. } => installed::list(&images().await?, json, cancel, output).await,
        ImageCommand::Delete { names, yes } => installed::delete(&images().await?, &names, yes, cancel, output).await,
        ImageCommand::Prune { yes } => installed::prune(&images().await?, yes, cancel, output).await,
    }
}

async fn prepare(images: &Images, order: Prepare, cancel: &CancellationToken, output: &mut Output) -> Result<u8, Halt> {
    let bake = with_flags(images.bake.clone(), order)?;
    if bake.platform.is_emulated(host::facts().arch) {
        output.warn(emulation_notice(bake.platform));
    }
    images.prepare(&bake, cancel).await?;
    output.print(&format!("docker image ready: {}", bake.target));
    output.print(&format!(
        "set `docker.image: \"{}\"` in your config to use it",
        bake.target
    ));
    Ok(0)
}

/// What to expect of a platform that this machine emulates. Swift only runs on Apple Silicon, so it has the first alone.
const fn emulation_notice(platform: LinuxPlatform) -> &'static str {
    match platform {
        LinuxPlatform::Amd64 => LinuxPlatform::EMULATION_NOTICE,
        LinuxPlatform::Arm64 => {
            "linux/arm64 runs under emulation on this machine, if its Docker can do that at all. Expect slower jobs, \
             and some software fails under emulation. Prefer linux/amd64 unless a job needs arm64."
        }
    }
}

/// `bake` as the command line changes it.
fn with_flags(mut bake: DockerBake, order: Prepare) -> Result<DockerBake, Failure> {
    let usable = |flag: &str, name: &str| {
        base_image_problem(name).map_or(Ok(()), |problem| {
            let text = format!("{flag} \"{name}\" is not usable: {problem}");
            Err(Failure::new(text, USAGE))
        })
    };
    if let Some(image) = &order.docker_image {
        usable("--docker-image", image.trim())?;
        bake.base = BaseImage::choose(&[Some(image)]);
    }
    usable("--target", &order.target)?;
    bake.target = order.target;
    if let Some(platform) = order.platform {
        bake.platform = LinuxPlatform::from_config_value(&platform).ok_or_else(|| {
            let text = format!("--platform must be linux/arm64 or linux/amd64, got \"{platform}\"");
            Failure::new(text, USAGE)
        })?;
    }
    if let Some(timeout) = order.timeout {
        let seconds = bake_timeout(&timeout).and_then(|seconds| u64::try_from(seconds).ok());
        bake.step_timeout = seconds.map(Duration::from_secs).ok_or_else(|| {
            let text = format!("--timeout must be a duration from 1m to 1d, such as 45m or 2h, got \"{timeout}\"");
            Failure::new(text, USAGE)
        })?;
    }
    bake.provision_script = order.provision_script.or(bake.provision_script);
    Ok(bake)
}

async fn digest(reference: &str, cancel: &CancellationToken, output: &mut Output) -> Result<u8, Halt> {
    if let Some(problem) = base_image_problem(reference) {
        let text = format!("'{reference}' is not a usable image reference: {problem}");
        return Err(Failure::new(text, USAGE).into());
    }
    if reference.contains('@') {
        let text = format!("'{reference}' is already digest-pinned — there is nothing to resolve");
        return Err(Failure::new(text, USAGE).into());
    }
    let digest = cancel.run_until_cancelled(Registry.digest(reference)).await;
    let digest = digest.ok_or(Halt::Cancelled)?.map_err(|error| match error {
        ImageError::MalformedFeed { why, .. } => {
            Failure::new(format!("could not resolve a digest for {reference}: {why}"), RUNTIME)
        }
        error => error.into(),
    })?;
    output.print(&format!("{reference}@{digest}"));
    output.print(&format!("pin it: base_image: \"{reference}@{digest}\""));
    Ok(0)
}

/// Looks for a newer version, and with `is_applied` makes the image again if there is one. An image that is `named` is
/// looked at even when the config turns that off.
async fn update(
    images: &Images,
    named: Option<&str>,
    is_applied: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let is_meant = |candidate: &&Candidate| match named {
        Some(name) => name == candidate.image || name == images.bake.target,
        None => images.mode != ImageUpdateMode::Off,
    };
    let Some(candidate) = images.candidate.as_ref().filter(is_meant) else {
        if let Some(name) = named {
            let text = format!(
                "'{name}' has nothing to check: it is not a configured image, or its base_image is pinned to a digest"
            );
            return Err(Failure::new(text, USAGE).into());
        }
        output.print("no image has a registry source that can move (all are off or pinned)");
        return Ok(0);
    };
    let name = &candidate.image;
    let status = cancel.run_until_cancelled(images.check(candidate)).await;
    let status = status.ok_or(Halt::Cancelled)?;
    output.print(&format!("{name}: {}", describe(&status)));
    if !matches!(status, UpdateStatus::UpdateAvailable { .. }) {
        return Ok(0);
    }
    if !is_applied {
        output.print(&format!("run `kinhin image update --apply` to rebuild {name}"));
        return Ok(0);
    }
    output.print(&format!("rebuilding {name}…"));
    images.update(cancel).await?;
    output.print(&format!("image ready: {name}"));
    Ok(0)
}

fn describe(status: &UpdateStatus) -> String {
    // `sha256:` and twelve digits.
    let short = |digest: &str| digest.chars().take(19).collect::<String>();
    match status {
        UpdateStatus::UpToDate { digest } => format!("up to date ({})", short(digest)),
        UpdateStatus::BaselineRecorded { digest } => {
            format!("no earlier bake was recorded, so {} is now the baseline", short(digest))
        }
        UpdateStatus::UpdateAvailable { baked, latest } => {
            format!(
                "newer version available (baked {}, registry {})",
                short(baked),
                short(latest)
            )
        }
        UpdateStatus::NotTracked(why) => format!("not tracked: {why}"),
        UpdateStatus::CheckFailed(why) => format!("could not check: {why}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A test of the command only meets the platform that is foreign to its machine.
    #[test]
    fn each_emulated_platform_has_its_notice() {
        for platform in [LinuxPlatform::Amd64, LinuxPlatform::Arm64] {
            assert!(emulation_notice(platform).starts_with(platform.as_str()));
        }
    }
}
