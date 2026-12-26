//! `image prepare --container`. `ImageCommand.containerBakes`.

use kinhin_config::{Container, LINUX_IMAGE};
use kinhin_daemon::{AppleBake, Images};
use kinhin_domain::LinuxPlatform;
use tokio_util::sync::CancellationToken;

use super::super::Halt;
use super::with_flags;
use crate::arguments::Prepare;
use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// Makes the images for Apple containers that `order` asks for.
pub(super) async fn prepare(
    images: &Images,
    order: Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let bakes = bakes(images, &order)?;
    if bakes
        .iter()
        .any(|bake| bake.linux.platform != LinuxPlatform::Arm64.into())
    {
        output.warn(LinuxPlatform::CONTAINER_EMULATION_NOTICE);
    }
    for bake in &bakes {
        images.prepare_container(bake, cancel).await?;
        output.print(&format!("container image ready: {}", bake.linux.target));
    }
    if let ([bake], None) = (bakes.as_slice(), &order.apple.pool) {
        let target = &bake.linux.target;
        output.print(&format!("set `container.image: \"{target}\"` in your config to use it"));
    }
    clean_up(images, order.apple.clean_builder, cancel, output).await
}

/// Removes the VM that built the images, or says what it holds.
async fn clean_up(
    images: &Images,
    is_asked: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    if !is_asked {
        output.print(
            "the container builder keeps a build cache that can be large after a big base image; `kinhin image prepare \
             --container --clean-builder` (or `container builder stop && container builder delete`) frees it",
        );
        return Ok(0);
    }
    match images.remove_container_builder(cancel).await {
        Ok(()) => output.print("container builder deleted; its build cache is freed"),
        Err(error) if error.is_cancelled() => return Err(error.into()),
        Err(error) => output.warn(&format!(
            "the images are ready, but the builder was not deleted: {error}"
        )),
    }
    Ok(0)
}

/// What the config and the command line say about them.
fn bakes(images: &Images, order: &Prepare) -> Result<Vec<AppleBake>, Failure> {
    let bakes = if order.all {
        if images.containers.is_empty() {
            return Err(Failure::new("--all needs a container: section", USAGE));
        }
        images.containers.clone()
    } else if let Some(name) = &order.apple.pool {
        vec![images.container_bake(image_of(images.container.as_ref(), name)?)]
    } else {
        // An image that a pool runs is made as the pool says, also when its name comes from the command line.
        vec![images.container_bake(order.target.as_deref().unwrap_or(LINUX_IMAGE))]
    };
    let base = ("--container-image", order.apple.container_image.as_deref());
    let platform = order.platform.as_deref().map(platform).transpose()?;
    let changed = bakes.into_iter().map(|bake| {
        let mut linux = with_flags(bake.linux, order, base)?;
        linux.platform = platform.map_or(linux.platform, Into::into);
        Ok(AppleBake { linux, ..bake })
    });
    changed.collect()
}

fn platform(value: &str) -> Result<LinuxPlatform, Failure> {
    LinuxPlatform::from_config_value(value).ok_or_else(|| {
        let text = format!("--platform must be linux/arm64 or linux/amd64, got \"{value}\"");
        Failure::new(text, USAGE)
    })
}

/// The image of the pool `name`.
fn image_of<'a>(container: Option<&'a Container>, name: &str) -> Result<&'a str, Failure> {
    let pools = container
        .map(|container| container.named_pools.as_slice())
        .unwrap_or_default();
    if let Some(pool) = pools.iter().find(|pool| pool.name.as_deref() == Some(name)) {
        return Ok(&pool.image);
    }
    let names: Vec<&str> = pools.iter().filter_map(|pool| pool.name.as_deref()).collect();
    let text = if names.is_empty() {
        "--pool needs named container pools, and the config has no container.pools:".to_owned()
    } else {
        format!("no container pool '{name}' — the config has: {}", names.join(", "))
    };
    Err(Failure::new(text, USAGE))
}
