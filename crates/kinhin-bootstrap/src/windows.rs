//! Runners in Windows containers and VMs, for which Swift has nothing. The scripts are for Windows PowerShell 5.1, which the images
//! of Windows Server and every Windows have.
//!
//! Only GitHub's runner so far, one for each of them: the users and the sandbox that keep several apart are for Linux.

use kinhin_domain::{ForgeId, ForgeRegistration, RegistrationGuest, RegistrationRequest};

use crate::BootstrapError;
use crate::github::jit;
use crate::quote::powershell_quote;
use crate::template::render;

/// Finds the runner, or downloads and checks it.
const AGENT: &str = include_str!("scripts/windows/github-agent.ps1").trim_ascii_end();
const REGISTER: &str = include_str!("scripts/windows/github-register.ps1");
const JIT: &str = include_str!("scripts/windows/github-jit.ps1");
/// Starts it as a process of the script.
pub(crate) const START: &str = include_str!("scripts/windows/github-start.ps1").trim_ascii_end();
/// Starts it so that it outlives the session of the script.
pub(crate) const START_TASK: &str = include_str!("scripts/windows/github-start-task.ps1").trim_ascii_end();

/// The script that puts GitHub's runner into an image of Windows, where [`registration_script`](crate::registration_script)
/// looks for it.
#[must_use]
pub const fn windows_agent_script() -> &'static str {
    AGENT
}

/// The script that registers the runner of `request` in `guest` and starts it with `start`.
pub(crate) fn registration_script(
    request: &RegistrationRequest<'_>,
    guest: RegistrationGuest,
    start: &str,
) -> Result<String, BootstrapError> {
    let forge = request.forge.credentials().forge;
    if forge != ForgeId::GitHub {
        return Err(BootstrapError::NotPorted { forge, guest });
    }
    if request.runner_count > 1 || request.route.runner_sandbox {
        return Err(BootstrapError::WindowsGuestShares);
    }
    if request.forge.registration() == ForgeRegistration::JitConfig {
        let configs = jit::configs(request)?;
        let config = powershell_quote(&configs.concat());
        return Ok(render(JIT, &[("agent", AGENT), ("config", &config), ("start", start)]));
    }
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    Ok(render(
        REGISTER,
        &[
            ("agent", AGENT),
            ("token", &powershell_quote(request.token.expose())),
            ("url", &powershell_quote(&request.forge.registration_url())),
            ("labels", &powershell_quote(&labels.join(","))),
            ("name", &powershell_quote(request.instance.as_str())),
            ("ephemeral", if request.route.ephemeral { "--ephemeral " } else { "" }),
            ("start", start),
        ],
    ))
}
