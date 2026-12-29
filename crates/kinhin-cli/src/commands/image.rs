//! `image`. `ImageCommand.swift` and `ImageUpdateCommand.swift`.

mod installed;
mod prepare;

use kinhin_config::{ImageUpdateMode, LINUX_VM_IMAGES};
use kinhin_daemon::{
    FollowedImage, ImageError, ImageSource, Images, Registry, Rollback, UpdateStatus, Workshop, base_image_problem,
};
use kinhin_domain::HostOs;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::arguments::{ImageCommand, Prepare};
use crate::failure::{CANCELLED, Failure, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::{Input, Machine};

/// How a command about images ended early.
pub(super) enum Halt {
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

/// Runs `command`.
pub(super) async fn run(mut machine: Machine, mut command: ImageCommand, output: &mut Output) -> Result<u8, Failure> {
    // Elsewhere there is nothing to choose: only a Mac has these VMs.
    if machine.tools.facts.os == HostOs::MacOs
        && let ImageCommand::Prepare(order) = &mut command
        && let Some(from) = order.vm.from.as_mut().filter(|from| from.is_empty())
    {
        from.push(choose_linux(&machine.input(), output).await?);
    }
    let work = async |workshop: &Workshop, cancel: &CancellationToken| {
        // Making an image is a large future.
        Box::pin(carry_out(workshop, command, cancel, output)).await
    };
    let result = until_ended(machine, work).await?;
    match result {
        Ok(code) => Ok(code),
        Err(Halt::Failed(failure)) => Err(failure),
        Err(Halt::Cancelled) => {
            output.note("cancelled — the images are as they were");
            Ok(CANCELLED)
        }
    }
}

/// Makes the image that `order` asks for.
pub(super) async fn make(
    workshop: &Workshop,
    order: Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let work = carry_out(workshop, ImageCommand::Prepare(Box::new(order)), cancel, output);
    // Making an image is a large future.
    Box::pin(work).await
}

/// Asks what a Linux VM is to be made from. `ImageCommand.pickCuratedLinuxImage`
async fn choose_linux(input: &Input, output: &mut Output) -> Result<String, Failure> {
    output.print("Linux images for Tart, all with the user admin and the password admin:");
    for (number, (title, reference)) in (1..).zip(LINUX_VM_IMAGES) {
        output.print(&format!("  {number}. {title} — {reference}"));
    }
    let count = LINUX_VM_IMAGES.len();
    output.ask(&format!("Choice [1-{count}]: "));
    let answer = input.line().await.unwrap_or_default();
    let chosen = answer.parse().ok().and_then(|number: usize| number.checked_sub(1));
    let chosen = chosen.and_then(|index| LINUX_VM_IMAGES.get(index));
    chosen.map(|(_, reference)| (*reference).to_owned()).ok_or_else(|| {
        let text = format!("pick a number between 1 and {count}, or name an image: --from IMAGE");
        Failure::new(text, USAGE)
    })
}

/// Does `work` with the log going to its file. A request to end the process cancels the token, which ends what Docker, Tart or
/// `container` does for it, so that no container or VM is left behind.
pub(super) async fn until_ended<T>(
    machine: Machine,
    work: impl AsyncFnOnce(&Workshop, &CancellationToken) -> T,
) -> Result<T, Failure> {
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
    let result = work(&workshop, &cancel).await;
    listening.abort();
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    Ok(result)
}

async fn carry_out(
    workshop: &Workshop,
    command: ImageCommand,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let images = async || workshop.images().await.map_err(Failure::from);
    match command {
        ImageCommand::Prepare(order) => prepare::prepare(workshop, &images().await?, *order, cancel, output).await,
        ImageCommand::Digest { reference, named } => {
            // The command line has one of them.
            digest(&reference.or(named).unwrap_or_default(), cancel, output).await
        }
        ImageCommand::Update { apply, image, .. } => {
            update(&images().await?, image.as_deref(), apply, cancel, output).await
        }
        ImageCommand::Rollback { image } => rollback(&images().await?, image.as_deref(), cancel, output).await,
        ImageCommand::List { json, runtime } => installed::list(&images().await?, &runtime, json, cancel, output).await,
        ImageCommand::Delete { names, yes } => installed::delete(&images().await?, &names, yes, cancel, output).await,
        ImageCommand::Prune { yes } => installed::prune(&images().await?, yes, cancel, output).await,
    }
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

/// Looks for newer versions, and with `is_applied` makes each image again that has one. An image that is `named` is looked at
/// even when the config turns that off.
async fn update(
    images: &Images,
    named: Option<&str>,
    is_applied: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let is_meant = |followed: &&FollowedImage| match named {
        Some(name) => name == followed.image.image || name == followed.name,
        None => followed.mode != ImageUpdateMode::Off,
    };
    let meant: Vec<_> = images.followed.iter().filter(is_meant).collect();
    if meant.is_empty() {
        if let Some(name) = named {
            let text = format!(
                "'{name}' has nothing to check: it is not a configured image, or its base_image is pinned to a digest or \
                 the name of a local VM"
            );
            return Err(Failure::new(text, USAGE).into());
        }
        output.print("no image has a registry source that can move (all are off or pinned)");
    }
    for followed in meant {
        follow(images, followed, is_applied, cancel, output).await?;
    }
    Ok(0)
}

/// Goes back to the version from before the newest one, when that has something bad in it.
async fn rollback(
    images: &Images,
    name: Option<&str>,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let earlier = images.earlier(name).await;
    let earlier = earlier.map_err(|problem| Failure::new(problem.to_string(), USAGE))?;
    let Rollback {
        image, source, digest, ..
    } = &earlier;
    output.print(&format!("rebuilding {image} from {source} at {digest}…"));
    images.roll_back(&earlier, cancel).await?;
    output.print(&format!("image ready: {image}"));
    output.print(&format!(
        "to stay on this version, pin it: base_image: \"{source}@{digest}\""
    ));
    Ok(0)
}

async fn follow(
    images: &Images,
    FollowedImage { image, .. }: &FollowedImage,
    is_applied: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), Halt> {
    let name = &image.image;
    let status = cancel.run_until_cancelled(images.check(image)).await;
    let status = status.ok_or(Halt::Cancelled)?;
    output.print(&format!("{name}: {}", describe(&status)));
    if !matches!(status, UpdateStatus::UpdateAvailable { .. }) {
        return Ok(());
    }
    if !is_applied {
        output.print(&format!("run `kinhin image update --apply` to rebuild {name}"));
        return Ok(());
    }
    output.print(&format!("rebuilding {name}…"));
    images.update(name, cancel).await?;
    output.print(&format!("image ready: {name}"));
    Ok(())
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
