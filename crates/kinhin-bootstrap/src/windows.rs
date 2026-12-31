//! Runners in Windows containers and VMs, for which Swift has nothing. The scripts are for Windows PowerShell 5.1, which the images
//! of Windows Server and every Windows have.
//!
//! There is one runner for each of them: the users and the sandbox that keep several apart are for Linux. A job runs as the
//! user of its runner and can read the credential, so the fleet refuses `isolation: strict` for the containers. In VMs only
//! GitHub's runner is there so far.

use kinhin_domain::{ForgeId, ForgeRegistration, IsolationMode, RegistrationGuest, RegistrationRequest};

use crate::BootstrapError;
use crate::azure::capabilities;
use crate::buildkite::buildkite_tags;
use crate::github::jit;
use crate::quote::{powershell_quote, windows_arguments};
use crate::template::render;
use crate::windows_image::{self as image, COMMON};
use crate::{RunnerVersion, gitea, gitlab};

/// Finds the runner, or installs it, and goes to its folder.
const ENTER: &str = include_str!("scripts/windows/enter.ps1");
/// Starts the `run.cmd` that is there.
const START: &str = include_str!("scripts/windows/start.ps1");
/// Starts GitHub's so that it outlives the session of the script.
const START_TASK: &str = include_str!("scripts/windows/github-start-task.ps1");
const GITHUB: &str = include_str!("scripts/windows/github-register.ps1");
const GITHUB_JIT: &str = include_str!("scripts/windows/github-jit.ps1");
const GITEA: &str = include_str!("scripts/windows/gitea-register.ps1");
const GITLAB: &str = include_str!("scripts/windows/gitlab-start.ps1");
const GITLAB_RUN: &str = include_str!("scripts/windows/gitlab-run.cmd");
const GITLAB_DEREGISTER: &str = include_str!("scripts/windows/gitlab-deregister.ps1").trim_ascii_end();
const BUILDKITE: &str = include_str!("scripts/windows/buildkite-start.ps1");
const AZURE: &str = include_str!("scripts/windows/azure-register.ps1");

/// A runner that ended is one that failed. GitHub's says nothing with its exit code.
const HAS_ENDED: &str = "$runner.HasExited";
/// The same for one that may have done its only job by now.
const HAS_FAILED: &str = "$runner.HasExited -and $runner.ExitCode -ne 0";

/// The script that registers and starts the runner of `request` in `guest`.
///
/// # Errors
/// [`BootstrapError::NotPorted`] for Bitbucket, Kinhin Relay and `isolation: strict` in a container, and for every forge
/// but GitHub in a VM, [`BootstrapError::WindowsGuestShares`] for several runners or a sandbox, and the errors of a runner
/// without the token that its forge makes for it.
pub(crate) fn registration_script(
    request: &RegistrationRequest<'_>,
    guest: RegistrationGuest,
) -> Result<String, BootstrapError> {
    let forge = request.forge.credentials().forge;
    let not_ported = BootstrapError::NotPorted { forge, guest };
    let is_vm = guest == RegistrationGuest::HyperVVm;
    let is_strict = request.route.isolation.mode == IsolationMode::Strict;
    if (is_vm && forge != ForgeId::GitHub) || (!is_vm && is_strict) {
        return Err(not_ported);
    }
    if request.runner_count > 1 || request.route.runner_sandbox {
        return Err(BootstrapError::WindowsGuestShares);
    }
    match forge {
        ForgeId::GitHub if is_vm => github(request, START_TASK),
        ForgeId::GitHub => github(request, &start("", 2, HAS_ENDED)),
        ForgeId::Gitea | ForgeId::Forgejo => Ok(gitea(request)),
        ForgeId::GitLab => gitlab(request),
        ForgeId::Buildkite => Ok(buildkite(request)),
        ForgeId::AzureDevOps => Ok(azure(request)),
        ForgeId::Bitbucket | ForgeId::KinhinRelay => Err(not_ported),
    }
}

fn enter(agent: &str) -> String {
    render(ENTER, &[("common", COMMON), ("agent", agent)])
}

/// Starts the runner with these arguments, and looks after so many seconds whether it `failed`.
fn start(arguments: &str, seconds: u8, failed: &str) -> String {
    let seconds = seconds.to_string();
    render(
        START,
        &[("arguments", arguments), ("seconds", &seconds), ("failed", failed)],
    )
}

fn labels(request: &RegistrationRequest<'_>) -> Vec<String> {
    request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec)
}

fn github(request: &RegistrationRequest<'_>, start: &str) -> Result<String, BootstrapError> {
    let enter = enter(image::GITHUB_AGENT);
    if request.forge.registration() == ForgeRegistration::JitConfig {
        let config = powershell_quote(&jit::configs(request)?.concat());
        return Ok(render(
            GITHUB_JIT,
            &[("enter", &enter), ("config", &config), ("start", start)],
        ));
    }
    Ok(render(
        GITHUB,
        &[
            ("enter", &enter),
            ("token", &powershell_quote(request.token.expose())),
            ("url", &powershell_quote(&request.forge.registration_url())),
            ("labels", &powershell_quote(&labels(request).join(","))),
            ("name", &powershell_quote(request.instance.as_str())),
            ("ephemeral", if request.route.ephemeral { "--ephemeral " } else { "" }),
            ("start", start),
        ],
    ))
}

/// Gitea and Forgejo. As in the other guests without `strict`, the server is not asked to hold the runner to one job.
fn gitea(request: &RegistrationRequest<'_>) -> String {
    let url = request.forge.registration_url();
    let labels = gitea::host_labels(&labels(request)).join(",");
    let arguments = [
        "-c",
        "config.yaml",
        "register",
        "--no-interactive",
        "--instance",
        &url,
        "--token-file",
        ".kinhin-token",
        "--name",
        request.instance.as_str(),
        "--labels",
        &labels,
    ];
    render(
        GITEA,
        &[
            ("enter", &enter(&image::gitea_agent(&RunnerVersion::PINNED_GITEA))),
            ("token", &powershell_quote(request.token.expose())),
            ("arguments", &powershell_quote(&windows_arguments(&arguments))),
            ("start", &start("", 2, HAS_ENDED)),
        ],
    )
}

fn gitlab(request: &RegistrationRequest<'_>) -> Result<String, BootstrapError> {
    let url = request.forge.registration_url();
    // There is one.
    let scripts = gitlab::runners(request)?.into_iter().map(|runner| {
        render(
            GITLAB,
            &[
                ("enter", &enter(&image::gitlab_agent(&RunnerVersion::PINNED_GITLAB))),
                ("url", &powershell_quote(url.trim_end_matches('/'))),
                ("token", &powershell_quote(runner.token.expose())),
                ("deregister", GITLAB_DEREGISTER),
                // The name of an instance holds nothing that a shell acts on.
                ("run", &render(GITLAB_RUN, &[("name", &runner.name)])),
                ("start", &start("", 2, HAS_FAILED)),
            ],
        )
    });
    Ok(scripts.collect())
}

/// An agent that cannot register ends within seconds, a little later than the others.
fn buildkite(request: &RegistrationRequest<'_>) -> String {
    let tags = buildkite_tags(&request.forge.labels(), request.labels.unwrap_or_default());
    render(
        BUILDKITE,
        &[
            (
                "enter",
                &enter(&image::buildkite_agent(&RunnerVersion::PINNED_BUILDKITE)),
            ),
            ("token", &powershell_quote(request.token.expose())),
            ("name", &powershell_quote(request.instance.as_str())),
            ("tags", &powershell_quote(&tags.join(","))),
            ("one_job", if request.route.ephemeral { "true" } else { "false" }),
            ("start", &start("", 5, HAS_FAILED)),
        ],
    )
}

fn azure(request: &RegistrationRequest<'_>) -> String {
    // The agent takes its environment for its capabilities.
    let capabilities = capabilities(&request.forge.labels(), request.labels.unwrap_or_default());
    let set = |capability: &String| {
        let (name, value) = capability.split_once('=').unwrap_or((capability, "true"));
        let (name, value) = (powershell_quote(name), powershell_quote(value));
        format!("[Environment]::SetEnvironmentVariable({name}, {value})")
    };
    let capabilities: Vec<_> = capabilities.iter().map(set).collect();
    let once = if request.route.ephemeral { " --once" } else { "" };
    render(
        AZURE,
        &[
            ("enter", &enter(&image::azure_agent(&RunnerVersion::PINNED_AZURE))),
            ("capabilities", &capabilities.join("\n")),
            ("url", &powershell_quote(&request.forge.registration_url())),
            ("token", &powershell_quote(request.token.expose())),
            ("pool", &powershell_quote(request.forge.scope())),
            ("name", &powershell_quote(request.instance.as_str())),
            ("start", &start(once, 2, HAS_FAILED)),
        ],
    )
}
