//! GitLab. Its runner is a single program that takes one job (`run-single`) with a token of its own, which the forge
//! made with the runner, and then deletes itself on the server.

mod host;
pub(crate) mod install;
mod release;

pub(crate) use host::host_registration;
pub use install::gitlab_runner_install_script;
pub use release::{GITLAB_API, GITLAB_RUNNER_RELEASES, gitlab_runner_asset};

use kinhin_domain::{IsolationMode, RegistrationRequest, Secret};

use crate::BootstrapError;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{PRELUDE, shared_copy_script};
use crate::template::render;
use crate::user_agents::{EarlyEnd, SandboxedAgent, UserAgent, sandboxed_script, start_check_script};

const SINGLE: &str = include_str!("scripts/gitlab/single.sh");
const DEREGISTER: &str = include_str!("scripts/gitlab/deregister.sh").trim_ascii_end();
const ISOLATED: &str = include_str!("scripts/gitlab/isolated.sh");
const ISOLATED_AGENT: &str = include_str!("scripts/gitlab/isolated-agent.sh");
const SANDBOXED_AGENT: &str = include_str!("scripts/gitlab/sandboxed-agent.sh").trim_ascii_end();

/// Puts a program in the place of `bash` that revokes the runner's token before the first stage of the job. The runner
/// starts that stage before it exports any variable of the job, so nothing the job controls reaches the program. A
/// runner's own hook (`pre_build_script`) would be too late: a job can skip it.
const REVOKING_SHELL: &str = include_str!("scripts/gitlab/revoking-shell.sh").trim_ascii_end();
const SHELL_PATH: &str = include_str!("scripts/gitlab/shell-path.sh").trim_ascii_end();
/// They keep every job on the runner's shell path: the step runner would start a job without the program above. A
/// runner's settings win over the job's variables.
const SHELL_FLAGS: &str =
    " --shell bash --feature-flags FF_CONCRETE:false --feature-flags FF_SCRIPT_TO_STEP_MIGRATION:false";

/// Where a container image has the runner, and where runner users have theirs.
const DIRECTORY: &str = "/opt/gitlab-runner";

/// The registration script.
///
/// The token gets to the runner over a pipe or in a file that is deleted before the start, never as an argument. The
/// runner needs it until it has a job, so it stays in the environment of that process, which the job can read. That is
/// why a `strict` instance has it revoked before the job; the fleet then deletes the runner.
///
/// # Errors
/// [`BootstrapError::StrictGitLabShares`] for a strict instance with several runners or a sandbox, and
/// [`BootstrapError::MissingRunnerToken`] when a runner has no token.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    let is_strict = request.route.isolation.mode == IsolationMode::Strict;
    if is_strict && (request.runner_count > 1 || request.route.runner_sandbox) {
        return Err(BootstrapError::StrictGitLabShares);
    }
    let runners = runners(request)?;
    let url = request.forge.registration_url();
    let url = url.trim_end_matches('/');
    Ok(match &*runners {
        _ if request.route.runner_sandbox => sandboxed(url, &runners, guest),
        [runner] => single(url, runner, is_strict, guest),
        _ => isolated(url, &runners, request.route.runner_user_sudo, guest),
    })
}

pub(crate) struct Runner<'a> {
    pub(crate) name: String,
    pub(crate) token: &'a Secret<String>,
}

/// The runners of the instance, each with the token the forge made for it.
pub(crate) fn runners<'a>(request: &RegistrationRequest<'a>) -> Result<Vec<Runner<'a>>, BootstrapError> {
    let token_of = |name: String| match request.runner_tokens.get(&name) {
        Some(token) => Ok(Runner { name, token }),
        None => Err(BootstrapError::MissingRunnerToken(name)),
    };
    runner_names(request).into_iter().map(token_of).collect()
}

fn single(url: &str, runner: &Runner<'_>, is_strict: bool, guest: Guest) -> String {
    let when_strict = |text| if is_strict { text } else { "" };
    render(
        SINGLE,
        &[
            ("directory", &guest.word("gitlab-runner")),
            ("program", &guest.word("gitlab-runner/gitlab-runner")),
            ("name", &shell_quote(&runner.name)),
            ("revoking_shell", when_strict(REVOKING_SHELL)),
            ("token", &shell_quote(runner.token.expose())),
            ("shell_path", when_strict(SHELL_PATH)),
            ("shell_flags", when_strict(SHELL_FLAGS)),
            ("deregister", &DEREGISTER.replace('\n', "\n  ")),
            ("url", &shell_quote(url)),
        ],
    )
}

/// One guest user per runner. Every directory is ready before the first runner starts, since a started one already runs
/// job code.
fn isolated(url: &str, runners: &[Runner<'_>], sudo: bool, guest: Guest) -> String {
    let command = render(ISOLATED_AGENT, &[("deregister", DEREGISTER)]);
    let agent = |(index, runner): (usize, &Runner<'_>)| {
        let label = format!("gitlab runner '{}'", runner.name);
        UserAgent::new(
            index,
            format!("{DIRECTORY}/run-{index}"),
            label,
            "runner.log",
            "runner.pid",
        )
    };
    let agents: Vec<_> = (1..).zip(runners).map(agent).collect();
    let users: Vec<_> = agents.iter().map(|agent| agent.set_up_script(sudo)).collect();
    let starts: Vec<_> = agents
        .iter()
        .zip(runners)
        .map(|(agent, runner)| {
            agent.start_script(&command, &[url, &runner.name], Some(("CI_SERVER_TOKEN", runner.token)))
        })
        .collect();
    let program = guest.path("gitlab-runner/gitlab-runner");
    let shared_copy = shared_copy_script(&program, &format!("{DIRECTORY}/gitlab-runner"));
    render(
        ISOLATED,
        &[
            ("prelude", PRELUDE),
            ("shared_copy", &shared_copy),
            ("users", &users.join("\n")),
            ("starts", &starts.join("\n")),
            ("check", &start_check_script(&agents, EarlyEnd::FailsOnError)),
            ("count", &runners.len().to_string()),
        ],
    )
}

fn sandboxed(url: &str, runners: &[Runner<'_>], guest: Guest) -> String {
    let agent = |(index, runner): (usize, &Runner<'_>)| {
        let secret = shell_quote(runner.token.expose());
        let arguments = [url, &runner.name];
        SandboxedAgent::new(index, runner.name.clone(), &secret, SANDBOXED_AGENT, &arguments)
    };
    let agents: Vec<_> = (1..).zip(runners).map(agent).collect();
    sandboxed_script(&guest.word("gitlab-runner/gitlab-runner"), &agents, None)
}
