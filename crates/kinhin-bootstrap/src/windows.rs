//! Runners in Windows containers, for which Swift has nothing. The scripts are for Windows PowerShell 5.1, which the images
//! of Windows Server have.
//!
//! Only GitHub's runner so far, one for each container: the users and the sandbox that keep several apart are for Linux.

use kinhin_domain::{ForgeId, ForgeRegistration, RegistrationGuest, RegistrationRequest};

use crate::BootstrapError;
use crate::github::jit;
use crate::quote::powershell_quote;
use crate::template::render;

/// Finds the runner, or downloads and checks it.
const AGENT: &str = include_str!("scripts/windows/github-agent.ps1").trim_ascii_end();
const REGISTER: &str = include_str!("scripts/windows/github-register.ps1");
const JIT: &str = include_str!("scripts/windows/github-jit.ps1");
const START: &str = include_str!("scripts/windows/github-start.ps1").trim_ascii_end();

/// The script that registers and starts the runner of `request`.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>) -> Result<String, BootstrapError> {
    let forge = request.forge.credentials().forge;
    if forge != ForgeId::GitHub {
        let guest = RegistrationGuest::WindowsContainer;
        return Err(BootstrapError::NotPorted { forge, guest });
    }
    if request.runner_count > 1 || request.route.runner_sandbox {
        return Err(BootstrapError::WindowsContainerShares);
    }
    if request.forge.registration() == ForgeRegistration::JitConfig {
        let configs = jit::configs(request)?;
        let config = powershell_quote(&configs.concat());
        return Ok(render(JIT, &[("agent", AGENT), ("config", &config), ("start", START)]));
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
            ("start", START),
        ],
    ))
}
