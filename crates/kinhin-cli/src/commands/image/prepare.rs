//! `image prepare`. `ImageCommand.swift`.

mod container;
mod disk;

use std::path::Path;
use std::time::Duration;

use kinhin_config::{LINUX_IMAGE, WINDOWS_IMAGE, bake_timeout};
use kinhin_core::host;
use kinhin_daemon::{BaseImage, DockerBake, Images, TartBake, TartBase, VmSource, Workshop, base_image_problem};
use kinhin_domain::{DockerPlatform, LinuxPlatform, RuntimeId};
use tokio_util::sync::CancellationToken;

use super::Halt;
use crate::arguments::Prepare;
use crate::commands::toolchains::prepare_project;
use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// Makes what `order` asks for: the image of the containers, those of the VMs, that of a project, or a VM to make one from.
pub(super) async fn prepare(
    workshop: &Workshop,
    images: &Images,
    order: Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    if order.apple.container {
        return container::prepare(images, order, cancel, output).await;
    }
    if order.disk.hyperv {
        return disk::prepare(workshop, order, cancel, output).await;
    }
    if order.docker {
        return prepare_docker(images, order, cancel, output).await;
    }
    if !images.runtimes().contains(&RuntimeId::Tart) {
        let text = if order.of.project.is_some() {
            "images for projects are made for Tart VMs, which only run on a Mac"
        } else {
            "Tart VMs only run on a Mac. To make the image of the Docker containers, add --docker"
        };
        return Err(Failure::new(text, USAGE).into());
    }
    if let Some(project) = &order.of.project {
        let project = (project.as_str(), order.of.git_ref.as_deref());
        prepare_project(workshop, images, project, cancel, output).await??;
        return Ok(0);
    }
    if order.vm.linux {
        return create_vm(images, &order, cancel, output).await;
    }
    for bake in vm_bakes(images, &order)? {
        images.prepare_vm(&bake, cancel).await?;
        let target = &bake.target;
        output.print(&format!("image ready: {target}"));
        if order.image.is_none() && !order.all && *target != images.vm.target {
            output.print(&format!("set `image: \"{target}\"` in your config to use it"));
        }
    }
    Ok(0)
}

/// What the command line says about the images of VMs.
fn vm_bakes(images: &Images, order: &Prepare) -> Result<Vec<TartBake>, Failure> {
    let timeout = order.timeout.as_deref().map(step_timeout).transpose()?;
    let mut bakes: Vec<TartBake> = match &order.image {
        _ if order.all => [&images.vm].into_iter().chain(&images.other_vms).cloned().collect(),
        Some(name) => vec![named(images, name)?.clone()],
        None => vec![images.vm.clone()],
    };
    for bake in &mut bakes {
        if let Some(source) = &order.source {
            usable("--source", source)?;
            bake.base = TartBase::new(source);
        }
        if let Some(target) = &order.target {
            own_name(images, target)?;
            bake.target.clone_from(target);
        }
        bake.step_timeout = timeout.unwrap_or(bake.step_timeout);
        bake.provision_script = order.provision_script.clone().or(bake.provision_script.take());
    }
    Ok(bakes)
}

fn named<'a>(images: &'a Images, name: &str) -> Result<&'a TartBake, Failure> {
    let mut all = [&images.vm].into_iter().chain(&images.other_vms);
    all.find(|bake| bake.target == name).ok_or_else(|| {
        let text = format!("'{name}' is neither `image:` nor an entry of `images:` in the config");
        Failure::new(text, USAGE)
    })
}

/// Makes a Linux VM and no image. `TartLinuxVMCreator` in Swift, which also makes one without a system in it.
async fn create_vm(
    images: &Images,
    order: &Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    // The command line has both.
    let name = order.target.as_deref().unwrap_or_default();
    own_name(images, name)?;
    let source = if let Some(installer) = &order.vm.iso {
        let installer = existing("--iso", installer)?;
        output.note(
            "install the system in the window of the VM. It needs an SSH server, and a user 'admin' who may use sudo without \
             a password and has the public key from ~/.tart/ssh of this Mac in ~/.ssh/authorized_keys. Shut the VM down \
             when it is finished",
        );
        VmSource::Installer(installer)
    } else {
        let from = order.vm.from.iter().flatten().next_back().map_or("", String::as_str);
        usable("--from", from)?;
        VmSource::Image(from)
    };
    images.create_linux_vm(name, source, cancel).await?;
    output.print(&format!("Linux VM ready: {name}"));
    output.print("put the runner agents into an image made from it with:");
    output.print(&format!("  kinhin image prepare --source {name}"));
    Ok(0)
}

/// Tart only says that a disk is wrong once there is a VM.
fn existing<'a>(flag: &str, file: &'a Path) -> Result<&'a Path, Failure> {
    if file.is_file() {
        Ok(file)
    } else {
        let text = format!("{flag} {}: there is no such file", file.display());
        Err(Failure::new(text, USAGE))
    }
}

/// Whether `name` can be an argument of a tool.
fn usable(flag: &str, name: &str) -> Result<(), Failure> {
    base_image_problem(name).map_or(Ok(()), |problem| {
        let text = format!("{flag} \"{name}\" is not usable: {problem}");
        Err(Failure::new(text, USAGE))
    })
}

/// Whether an image of Tart can have the `name` of `--target`.
fn own_name(images: &Images, name: &str) -> Result<(), Failure> {
    usable("--target", name)?;
    if name.contains('/') {
        let text = format!("--target \"{name}\" is not usable: only an image in a registry has a '/' in its name");
        return Err(Failure::new(text, USAGE));
    }
    if images.naming.is_ours(name) {
        // The fleet would remove it.
        let text = format!("--target \"{name}\" is not usable: this is how kinhin names the VMs of runners");
        return Err(Failure::new(text, USAGE));
    }
    Ok(())
}

fn step_timeout(timeout: &str) -> Result<Duration, Failure> {
    let seconds = bake_timeout(timeout).and_then(|seconds| u64::try_from(seconds).ok());
    seconds.map(Duration::from_secs).ok_or_else(|| {
        let text = format!("--timeout must be a duration from 1m to 1d, such as 45m or 2h, got \"{timeout}\"");
        Failure::new(text, USAGE)
    })
}

async fn prepare_docker(
    images: &Images,
    order: Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let mut bake = images.bake.clone();
    if let Some(platform) = &order.platform {
        let platform = DockerPlatform::from_config_value(platform).ok_or_else(|| {
            let text = format!("--platform must be linux/arm64, linux/amd64 or windows/amd64, got \"{platform}\"");
            Failure::new(text, USAGE)
        })?;
        if platform.is_windows() != bake.platform.is_windows() {
            // What the config names is for the other system.
            bake.base = BaseImage::choose_for(platform, &[]);
            bake.toolchains = None;
            bake.provision_script = None;
        }
        bake.platform = platform;
    }
    let usual = if bake.platform.is_windows() {
        WINDOWS_IMAGE
    } else {
        LINUX_IMAGE
    };
    usual.clone_into(&mut bake.target);
    let bake = with_flags(bake, &order, ("--docker-image", order.docker_image.as_deref()))?;
    let emulated = bake
        .platform
        .linux()
        .filter(|platform| platform.is_emulated(host::facts().arch));
    if let Some(platform) = emulated {
        output.warn(emulation_notice(platform));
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

/// `bake` as the command line changes it. `source` is what a flag says that it is made from, and the name of the flag.
fn with_flags(
    mut bake: DockerBake,
    order: &Prepare,
    (flag, source): (&str, Option<&str>),
) -> Result<DockerBake, Failure> {
    if let Some(image) = source {
        usable(flag, image.trim())?;
        bake.base = BaseImage::choose(&[Some(image)]);
    }
    if let Some(target) = &order.target {
        usable("--target", target)?;
        bake.target.clone_from(target);
    }
    if let Some(timeout) = &order.timeout {
        bake.step_timeout = step_timeout(timeout)?;
    }
    bake.provision_script = order.provision_script.clone().or(bake.provision_script);
    Ok(bake)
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
