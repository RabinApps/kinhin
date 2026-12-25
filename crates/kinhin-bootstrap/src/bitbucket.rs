//! Bitbucket Pipelines. Its runner is a Java program that comes with a JDK here. The forge makes a runner before there is
//! a guest for it, and its credential is a bundle: the workspace, the repository or nothing, the runner, and the id and
//! the secret of an OAuth client, with `|` between them.

mod host;
pub(crate) mod install;
mod release;

pub(crate) use host::host_registration;
pub use install::bitbucket_runner_install_script;
pub use release::{BITBUCKET_RUNNER_DIGEST, BITBUCKET_RUNNER_DOWNLOADS, BitbucketRunnerParts, bitbucket_runner_parts};

/// How the lines about steps begin in the runner's log, after their time.
pub const BITBUCKET_STEP_LINES: [&str; 3] = [
    BITBUCKET_STEP_STARTED,
    BITBUCKET_STEP_COMPLETED,
    BITBUCKET_STEP_FINISHED,
];
/// A step begins.
pub const BITBUCKET_STEP_STARTED: &str = "Executing step.";
/// Its result is known, and follows.
pub const BITBUCKET_STEP_COMPLETED: &str = "Completing step with result ";
/// It is over.
pub const BITBUCKET_STEP_FINISHED: &str = "Finished executing step.";
/// The line before those of each log, in what is read of the logs of an instance.
pub const BITBUCKET_LOG_HEADER: &str = "KINHIN-RUNNER-LOG";

use kinhin_domain::{IsolationMode, RegistrationRequest, Secret};

use crate::BootstrapError;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{PRELUDE, Template};
use crate::template::render;
use crate::user_agents::{EarlyEnd, SandboxedAgent, UserAgent, sandboxed_script, start_check_script};

const SINGLE: &str = include_str!("scripts/bitbucket/single.sh");
const ISOLATED: &str = include_str!("scripts/bitbucket/isolated.sh");
const ISOLATED_AGENT: &str = include_str!("scripts/bitbucket/isolated-agent.sh");
const SANDBOXED_AGENT: &str = include_str!("scripts/bitbucket/sandboxed-agent.sh").trim_ascii_end();
/// Writes the program that starts the runner with the JDK beside it, which only works from its own directory.
const LAUNCHER: &str = include_str!("scripts/bitbucket/launcher.sh");

/// Stops the script when the VM runs another system than its runners were made for: no step would ever find them.
const GUEST_CHECK: &str = include_str!("scripts/bitbucket/guest-check.sh");

/// What Bitbucket calls the system of a guest whose pool or account has `labels`. A runner is made before its guest, so
/// the labels decide: what names Linux, or a runtime of containers, is a Linux shell, and the rest is a Mac.
#[must_use]
pub fn bitbucket_guest_platform(labels: &[String]) -> &'static str {
    let is_linux = |label: &String| {
        ["kinhin-container", "kinhin-docker", "linux", "linux.shell"].contains(&&*label.to_lowercase())
    };
    if labels.iter().any(is_linux) {
        "linux.shell"
    } else {
        "macos"
    }
}

const LOG: &str = "runner.log";

/// The registration script.
///
/// The bundle gets to the runner in a file that is deleted before the start or over a pipe. The runner itself takes the
/// OAuth secret as an argument, so `ps` shows it to every user of the guest. In a sandbox no other runner sees it. That is
/// why a `strict` job needs a runner outside its guest, which no script starts. The runner knows no single job either:
/// it stays until the fleet replaces the instance.
///
/// # Errors
/// [`BootstrapError::StrictBitbucket`] for a strict instance, and [`BootstrapError::MissingBitbucketBundle`] when a runner
/// has no credential.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    if request.route.isolation.mode == IsolationMode::Strict {
        return Err(BootstrapError::StrictBitbucket);
    }
    let runners = runners(request)?;
    let labels = [request.labels.unwrap_or_default(), &request.forge.labels()].concat();
    let system = System::of(guest, &labels);
    Ok(match &*runners {
        _ if request.route.runner_sandbox => sandboxed(&runners, guest),
        [runner] => single(runner, guest, &system),
        _ => isolated(&runners, request.route.runner_user_sudo, guest, &system),
    })
}

/// The system of the guest, as far as it is known here.
struct System {
    /// The value of `--runtime`. A VM finds it out by itself.
    runtime: &'static str,
    check: String,
}

impl System {
    fn of(guest: Guest, labels: &[String]) -> Self {
        match guest {
            Guest::Container => Self {
                runtime: "linux-shell",
                check: String::new(),
            },
            Guest::Vm => Self {
                runtime: "auto",
                check: render(GUEST_CHECK, &[("platform", bitbucket_guest_platform(labels))]),
            },
        }
    }
}

struct Runner<'a> {
    name: String,
    bundle: &'a Secret<String>,
}

fn runners<'a>(request: &RegistrationRequest<'a>) -> Result<Vec<Runner<'a>>, BootstrapError> {
    let bundle_of = |name: String| match request.runner_tokens.get(&name) {
        Some(bundle) => Ok(Runner { name, bundle }),
        None => Err(BootstrapError::MissingBitbucketBundle(name)),
    };
    runner_names(request).into_iter().map(bundle_of).collect()
}

fn single(Runner { name, bundle }: &Runner<'_>, guest: Guest, system: &System) -> String {
    render(
        SINGLE,
        &[
            ("guest_check", &system.check),
            ("directory", &guest.word("bitbucket-runners")),
            ("program", &guest.word("bitbucket-runner/runner.sh")),
            ("runtime", &shell_quote(system.runtime)),
            ("name", &shell_quote(name)),
            // The name of an instance holds nothing that a shell acts on.
            ("plain_name", name),
            ("bundle", &shell_quote(bundle.expose())),
        ],
    )
}

/// One guest user per runner, with a copy of the runner and the JDK. Every directory is ready before the first runner
/// starts, since a started one already runs job code.
fn isolated(runners: &[Runner<'_>], sudo: bool, guest: Guest, system: &System) -> String {
    let directory = |index| format!("/opt/bitbucket-runners/run-{index}");
    let agent = |(index, runner): (usize, &Runner<'_>)| {
        let label = format!("bitbucket runner '{}'", runner.name);
        UserAgent::new(index, directory(index), label, LOG, "runner.pid")
    };
    let agents: Vec<_> = (1..).zip(runners).map(agent).collect();
    let template = guest.path("bitbucket-runner");
    let template = Template {
        path: &template,
        program: "bin/start.sh",
        fallback: None,
    };
    let set_up = |agent: &UserAgent| {
        let work = format!("{}/work", agent.directory);
        agent.set_up_copy_script(template, Some(&work), sudo)
    };
    let users: Vec<_> = agents.iter().map(set_up).collect();
    let start = |(agent, runner): (&UserAgent, &Runner<'_>)| {
        let launcher = launcher(&shell_quote(&agent.directory));
        let command = render(ISOLATED_AGENT, &[("launcher", &launcher)]);
        let secret = ("KINHIN_BITBUCKET_BUNDLE", runner.bundle);
        agent.start_script(&command, &[system.runtime], Some(secret))
    };
    let starts: Vec<_> = agents.iter().zip(runners).map(start).collect();
    render(
        ISOLATED,
        &[
            ("guest_check", &system.check),
            ("prelude", PRELUDE),
            ("users", &users.join("\n")),
            ("starts", &starts.join("\n")),
            ("check", &start_check_script(&agents, EarlyEnd::Fails)),
            ("count", &runners.len().to_string()),
        ],
    )
}

fn sandboxed(runners: &[Runner<'_>], guest: Guest) -> String {
    let agent = |(index, runner): (usize, &Runner<'_>)| {
        let bundle = shell_quote(runner.bundle.expose());
        SandboxedAgent::new(index, runner.name.clone(), &bundle, SANDBOXED_AGENT, &[])
    };
    let agents: Vec<_> = (1..).zip(runners).map(agent).collect();
    sandboxed_script(&format!("-a {}/.", guest.word("bitbucket-runner")), &agents, Some(LOG))
}

/// [`LAUNCHER`] for a runner in `root`, a shell word.
pub(crate) fn launcher(root: &str) -> String {
    render(LAUNCHER, &[("root", root)])
}
