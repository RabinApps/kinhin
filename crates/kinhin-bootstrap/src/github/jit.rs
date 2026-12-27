//! Runners of a scale set. GitHub made them already, and hands out one text for each that holds all it starts with.
//!
//! The text is a credential. `run.sh` takes it from the environment as `ACTIONS_RUNNER_INPUT_JITCONFIG` in place of
//! `--jitconfig`, and removes it there before a job runs: `ps` shows arguments to everyone. It comes to that shell in a file
//! that only the runner's user can read and that is gone before `run.sh` starts.
//!
//! Kinhin Relay hands out the same text for a job, but no server tells kinhin when that runner is done. So its status is
//! written down when it ends, by the one who started it and not by the user the job runs as.

use kinhin_domain::{RegistrationRequest, RunnerProcess};

use super::AGENT;
use super::install::download_newest;
use crate::BootstrapError;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX, Template};
use crate::template::render;

const SINGLE: &str = include_str!("../scripts/github/jit.sh");
const VM: &str = include_str!("../scripts/github/vm-jit.sh");
/// Fetches the runner for a VM whose image does not have it, which one for a scale set need not.
const DOWNLOAD: &str = include_str!("../scripts/github/download.sh");
const ISOLATED: &str = include_str!("../scripts/github/isolated-jit.sh");
const ISOLATED_START: &str = include_str!("../scripts/github/isolated-jit-start.sh");
const WATCHED_BEFORE: &str = include_str!("../scripts/github/watched-before.sh");
const WATCHED_STATE: &str = include_str!("../scripts/github/watched-state.sh");
/// What the runner takes the text from.
pub(super) const VARIABLE: &str = "ACTIONS_RUNNER_INPUT_JITCONFIG";
/// Starts the runner with the text in the file `$1`.
const RUN: &str = "ACTIONS_RUNNER_INPUT_JITCONFIG=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_JITCONFIG; \
    rm -f \"$1\"; exec ./run.sh > run.log 2>&1 </dev/null";

/// What is around the start of a runner. Nothing for one whose server tells when it is done.
#[derive(Default)]
pub(crate) struct Around {
    pub(crate) before: String,
    pub(crate) after: String,
}

impl Around {
    /// Has the status of the runner written down in a `guest`.
    pub(crate) fn watched(guest: Guest) -> (Self, &'static str) {
        let state = match guest {
            Guest::Container => "/var/run/kinhin-relay",
            Guest::Vm => "\"$HOME/.kinhin-relay\"",
        };
        let around = Self {
            before: render(WATCHED_BEFORE, &[("state", state)]) + "\n",
            after: format!("; echo \"$?\" > {state}/exit) >/dev/null 2>&1 </dev/null"),
        };
        (around, state)
    }
}

/// The script that prints how the runner of a job from Kinhin Relay is doing, for [`runner_process_from_output`].
#[must_use]
pub fn runner_process_script() -> String {
    WATCHED_STATE.to_owned()
}

/// What the output of [`runner_process_script`] says; `None` when that is nothing it prints.
#[must_use]
pub fn runner_process_from_output(output: &str) -> Option<RunnerProcess> {
    match output.trim() {
        "running" => Some(RunnerProcess::Running),
        "gone" => Some(RunnerProcess::Gone),
        other => {
            let status = other.strip_prefix("exited")?;
            Some(RunnerProcess::Exited(status.trim().parse().ok()))
        }
    }
}

/// The text of each runner of the instance.
pub(crate) fn configs<'a>(request: &RegistrationRequest<'a>) -> Result<Vec<&'a str>, BootstrapError> {
    let config_of = |name: String| match request.runner_tokens.get(&name) {
        Some(config) => Ok(config.expose().as_str()),
        None => Err(BootstrapError::MissingJitConfig(name)),
    };
    runner_names(request).into_iter().map(config_of).collect()
}

/// The script that starts the runners of a scale set.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    script(request, guest, &Around::default())
}

/// The script that starts the runner of a job from Kinhin Relay, which [`runner_process_script`] looks at.
pub(crate) fn watched_registration_script(
    request: &RegistrationRequest<'_>,
    guest: Guest,
) -> Result<String, BootstrapError> {
    let (around, state) = Around::watched(guest);
    script(request, guest, &around).map(|script| format!("{script}\necho \"$runner_pid\" > {state}/pid"))
}

fn script(request: &RegistrationRequest<'_>, guest: Guest, around: &Around) -> Result<String, BootstrapError> {
    let configs: Vec<_> = configs(request)?.into_iter().map(shell_quote).collect();
    let run = shell_quote(RUN);
    match &*configs {
        [config] if !request.route.runner_sandbox => {
            let pid_file = shell_quote(&format!("/var/run/kinhin-{}-r1.pid", request.instance));
            let template = match guest {
                Guest::Container => SINGLE,
                Guest::Vm => VM,
            };
            Ok(render(
                template,
                &[
                    ("config", config),
                    ("run", &run),
                    ("pid_file", &pid_file),
                    ("before", &around.before),
                    ("after", &around.after),
                ],
            ))
        }
        _ => Ok(isolated(request, &configs, &run, guest, around)),
    }
}

/// One guest user for each runner. Every directory is ready before the first runner starts, since a runner runs job code
/// at once.
fn isolated(request: &RegistrationRequest<'_>, configs: &[String], run: &str, guest: Guest, around: &Around) -> String {
    let is_sandboxed = request.route.runner_sandbox;
    let start = if is_sandboxed { "kinhin_start" } else { "kinhin_as" };
    let template = guest.path("actions-runner");
    let (mut users, mut starts) = (Vec::new(), Vec::new());
    for (index, config) in (1..).zip(configs) {
        let user = RunnerUser::new(index);
        let directory = format!("{AGENT}-{index}");
        let download = (guest == Guest::Vm).then(|| download_script(index, &directory));
        let directories = Directories {
            agent: &directory,
            template: Some(Template {
                path: &template,
                program: "config.sh",
                fallback: download.as_deref(),
            }),
            // GitHub was told `_work`, which is in the agent's directory.
            work: None,
        };
        users.push(user.set_up_script(&directories, request.route.runner_user_sudo));
        let write_config = user.secret_file_script(config, &format!("{directory}/.kinhin-jitconfig"));
        starts.push(render(
            ISOLATED_START,
            &[
                ("index", &index.to_string()),
                ("user", user.name()),
                ("write_config", &write_config),
                ("start", start),
                ("run", run),
                ("before", &around.before),
                ("after", &around.after),
            ],
        ));
    }
    let sandbox = if is_sandboxed {
        format!("\n{SANDBOX}")
    } else {
        String::new()
    };
    render(
        ISOLATED,
        &[
            ("prelude", PRELUDE),
            ("sandbox", &sandbox),
            ("users", &users.join("\n")),
            ("starts", &starts.join("\n")),
        ],
    )
}

/// Downloads the newest runner for the system of the guest into the `directory` of runner `index`. Tart only runs on Macs
/// with Apple silicon, so its VMs have that processor too.
fn download_script(index: usize, directory: &str) -> String {
    let (index, directory) = (index.to_string(), shell_quote(directory));
    let download = download_newest();
    let values = [("index", &*index), ("download", &download), ("directory", &directory)];
    render(DOWNLOAD, &values)
}
