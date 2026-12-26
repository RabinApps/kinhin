//! Docker in the report: `DoctorReportBuilder+RuntimeSections.swift` and `SetupStatusComputer+Runtimes.swift`.

use kinhin_config::Docker;
use kinhin_domain::{HostArch, HostOs, LinuxPlatform, RuntimeHealth};
use kinhin_schema::rpc::{
    DoctorReplyCheck, DoctorReplyDocker, DoctorReplyDockerAvailability, DoctorReplyDockerVersions,
};

use super::check;
use crate::{DockerFindings, ImageFound};

/// What Docker Desktop, the only Docker for Windows here, needs. macOS and Linux have others, which need less.
const DESKTOP_MEMORY_GB: u32 = 4;

/// Whether Docker is and can be installed, whatever the config says.
pub(crate) fn availability(os: HostOs, memory_gb: u32, is_installed: bool) -> DoctorReplyDockerAvailability {
    let is_short = os == HostOs::Windows && memory_gb < DESKTOP_MEMORY_GB;
    let reason = is_short
        .then(|| format!("Docker Desktop needs at least {DESKTOP_MEMORY_GB} GB of RAM (this PC has {memory_gb} GB)."));
    DoctorReplyDockerAvailability {
        installed: is_installed,
        supported: reason.is_none(),
        reason,
    }
}

pub(super) fn section(
    arch: HostArch,
    docker: &Docker,
    health: &RuntimeHealth,
    found: &DockerFindings,
) -> DoctorReplyDocker {
    let (state, fix) = match health {
        RuntimeHealth::Ready => ("ready", image_fix(docker, found.image.as_ref())),
        RuntimeHealth::Missing { fix, .. } => ("missing", Some(fix.clone())),
        RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => ("broken", Some(why.clone())),
    };
    let architecture = match &found.image {
        Some(ImageFound::Yes(architecture)) => Some(architecture.clone()),
        Some(ImageFound::No | ImageFound::Unknown(_)) | None => None,
    };
    DoctorReplyDocker {
        fix,
        image: docker.image.clone(),
        image_found: architecture.is_some(),
        image_architecture: architecture.filter(|name| !name.is_empty()),
        note: emulation(arch, docker),
        ok: health.is_ready(),
        platform: docker.platform.as_str().to_owned(),
        runtime_sandbox: docker.runtime_sandbox.map(|sandbox| sandbox.as_str().to_owned()),
        sandbox_found: found.has_sandbox,
        state: state.to_owned(),
        versions: found.versions.as_ref().map(|versions| DoctorReplyDockerVersions {
            desktop: versions.desktop.clone(),
            runc: versions.runc.clone(),
        }),
    }
}

fn emulation(arch: HostArch, docker: &Docker) -> Option<String> {
    let is_emulated = !docker.platform.is_windows() && docker.platform.architecture().is_emulated(arch);
    is_emulated.then(|| LinuxPlatform::EMULATION_NOTICE.to_owned())
}

/// Whether an image for `architecture` is the wrong one. One that does not say counts as right.
fn is_mismatch(docker: &Docker, architecture: &str) -> bool {
    !architecture.is_empty() && architecture != docker.platform.architecture().docker_architecture()
}

fn image_fix(docker: &Docker, image: Option<&ImageFound>) -> Option<String> {
    // kinhin makes no images for Windows.
    let prepare = if docker.platform.is_windows() {
        format!("docker pull {}", docker.image)
    } else {
        format!("kinhin image prepare --docker --target {}", docker.image)
    };
    match image {
        Some(ImageFound::Yes(architecture)) => is_mismatch(docker, architecture).then(|| {
            let platform = docker.platform.as_str();
            format!("image is {architecture} but docker.platform is {platform}: {prepare}")
        }),
        Some(ImageFound::Unknown(why)) => Some(unknown(docker, why)),
        Some(ImageFound::No) | None => Some(prepare),
    }
}

/// What is wrong with the image that was found, or why nobody knows. One that is only missing has no problem.
pub(crate) fn image_problem(docker: &Docker, image: Option<&ImageFound>) -> Option<String> {
    match image {
        Some(ImageFound::Yes(architecture)) => is_mismatch(docker, architecture).then(|| {
            let platform = docker.platform.as_str();
            format!("image is {architecture} but docker.platform is {platform}")
        }),
        Some(ImageFound::No) => None,
        Some(ImageFound::Unknown(why)) => Some(unknown(docker, why)),
        None => Some(unknown(docker, "Docker does not answer")),
    }
}

fn unknown(docker: &Docker, why: &str) -> String {
    format!("could not look for image '{}': {why}", docker.image)
}

pub(crate) fn checks(
    os: HostOs,
    arch: HostArch,
    docker: &Docker,
    health: &RuntimeHealth,
    image: Option<&ImageFound>,
) -> [DoctorReplyCheck; 2] {
    let (detail, action) = match health {
        RuntimeHealth::Ready => ("installed and the Docker daemon is reachable".to_owned(), None),
        RuntimeHealth::Missing { .. } => {
            let detail = match os {
                HostOs::MacOs => {
                    "the docker CLI is required for Linux container runners (Docker Desktop, OrbStack, or colima)"
                }
                HostOs::Linux => "jobs on this Linux host run in Docker, which is not installed",
                HostOs::Windows => "jobs on this Windows PC run in Docker, which is not installed",
            };
            (detail.to_owned(), Some("install_docker"))
        }
        RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => (why.clone(), None),
    };
    let name = &docker.image;
    let (is_good, mut found) = match image {
        None => (false, "run after the Docker daemon is reachable".to_owned()),
        Some(ImageFound::Yes(architecture)) if is_mismatch(docker, architecture) => {
            let platform = docker.platform.as_str();
            let fix = if docker.platform.is_windows() {
                "pull the right one"
            } else {
                "run image prepare"
            };
            let detail = format!("image '{name}' is {architecture} but docker.platform is {platform} — {fix}");
            (false, detail)
        }
        Some(ImageFound::Yes(_)) => (true, format!("image '{name}' found")),
        Some(ImageFound::No) => (false, format!("image '{name}' not local yet")),
        Some(ImageFound::Unknown(why)) => (false, unknown(docker, why)),
    };
    if let Some(notice) = emulation(arch, docker) {
        found = format!("{found} · {notice}");
    }
    let prepare = (!is_good && !docker.platform.is_windows()).then_some("prepare_docker_image");
    [
        check("docker-cli", "Docker", health.is_ready(), detail, action),
        check("docker-image", "Docker image prepared", is_good, found, prepare),
    ]
}
