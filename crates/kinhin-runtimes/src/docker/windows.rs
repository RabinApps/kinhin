//! Windows containers, for jobs on Windows. Swift has none.
//!
//! Each runs with Hyper-V isolation, in a small VM with a kernel of its own, also where Docker would share the one of the
//! host by default (Windows Server). Microsoft calls only that a security boundary. Everything in the container goes
//! through Windows PowerShell, which the images Server Core and Server have and Nano Server has not.

use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{HostOs, InstanceId, RuntimeError, RuntimeHealth, Secret, ShellResult};

use super::DockerSettings;
use super::health::{broken, start_advice};
use crate::powershell::{OPTIONS, RUN_INPUT, encode};
use crate::tool::Tool;

/// How long a container may take to start. The first one also downloads its image, which has several GB.
pub(super) const START_TIMEOUT: Duration = Duration::from_mins(30);

/// Keeps the container up. The runner starts in it later.
const IDLE_SCRIPT: &str = "while ($true) { Start-Sleep -Seconds 3600 }";

/// Whether the daemon, which said `kind`, runs Windows containers on a host with `os`.
pub(super) fn check_container_kind(os: HostOs, kind: Result<ShellResult, RuntimeError>) -> RuntimeHealth {
    if os != HostOs::Windows {
        return broken("docker.platform is windows/amd64, and only a Windows PC runs Windows containers");
    }
    match kind {
        Ok(result) if result.stdout.trim() == "windows" => RuntimeHealth::Ready,
        Ok(result) if result.succeeded() => broken(
            "Docker runs Linux containers, and docker.platform is windows/amd64 — choose \"Switch to Windows \
             containers\" in Docker Desktop's menu",
        ),
        Ok(_) | Err(_) => broken(start_advice(os)),
    }
}

/// The arguments of `docker run`. Windows has no limit on processes, no capabilities and no `no-new-privileges`, and its
/// daemon refuses those flags.
pub(super) fn run_arguments(settings: &DockerSettings, id: &InstanceId) -> Vec<String> {
    let cpus = settings.cpus.to_string();
    let memory = format!("{}M", u64::from(settings.memory_gb) * 1024);
    let arguments = [
        "run",
        "--detach",
        "--name",
        id.as_str(),
        "--isolation",
        "hyperv",
        "--cpus",
        &cpus,
        "--memory",
        &memory,
        "--platform",
        settings.platform.as_str(),
        "--rm",
        &settings.image,
        "powershell",
        "-NoLogo",
        "-NoProfile",
        "-Command",
        IDLE_SCRIPT,
    ];
    arguments.map(str::to_owned).into()
}

/// Runs `script`, which holds a credential, from standard input: every user of the host can read the arguments.
pub(super) fn exec_command(tool: &Tool, id: &InstanceId, script: &str, timeout: Duration) -> Command {
    let start = ["exec", "-i", id.as_str(), "powershell"];
    let arguments = start.into_iter().chain(OPTIONS).chain([RUN_INPUT]);
    Command {
        input: Some(Secret::new(encode(script).into_bytes())),
        ..tool.command(arguments, timeout)
    }
}
