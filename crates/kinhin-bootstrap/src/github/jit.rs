//! Runners of a scale set. GitHub made them already, and hands out one text for each that holds all it starts with.
//!
//! The text is a credential. `run.sh` takes it from the environment as `ACTIONS_RUNNER_INPUT_JITCONFIG` in place of
//! `--jitconfig`, and removes it there before a job runs: `ps` shows arguments to everyone. It comes to that shell in a file
//! that only the runner's user can read and that is gone before `run.sh` starts.

use kinhin_domain::RegistrationRequest;

use super::AGENT;
use crate::BootstrapError;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX, Template};
use crate::template::render;

const SINGLE: &str = include_str!("../scripts/github/jit.sh");
const ISOLATED: &str = include_str!("../scripts/github/isolated-jit.sh");
const ISOLATED_START: &str = include_str!("../scripts/github/isolated-jit-start.sh");
/// What the runner takes the text from.
pub(super) const VARIABLE: &str = "ACTIONS_RUNNER_INPUT_JITCONFIG";
/// Starts the runner with the text in the file `$1`.
const RUN: &str = "ACTIONS_RUNNER_INPUT_JITCONFIG=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_JITCONFIG; \
    rm -f \"$1\"; exec ./run.sh > run.log 2>&1 </dev/null";

/// The text of each runner of the instance.
pub(super) fn configs<'a>(request: &RegistrationRequest<'a>) -> Result<Vec<&'a str>, BootstrapError> {
    let config_of = |name: String| match request.runner_tokens.get(&name) {
        Some(config) => Ok(config.expose().as_str()),
        None => Err(BootstrapError::MissingJitConfig(name)),
    };
    runner_names(request).into_iter().map(config_of).collect()
}

/// The script that starts the runners of a scale set in a Linux container.
pub(crate) fn container_registration_script(request: &RegistrationRequest<'_>) -> Result<String, BootstrapError> {
    let configs: Vec<_> = configs(request)?.into_iter().map(shell_quote).collect();
    let run = shell_quote(RUN);
    match &*configs {
        [config] if !request.route.runner_sandbox => {
            let pid_file = shell_quote(&format!("/var/run/kinhin-{}-r1.pid", request.instance));
            Ok(render(
                SINGLE,
                &[("config", config), ("run", &run), ("pid_file", &pid_file)],
            ))
        }
        _ => Ok(isolated(request, &configs, &run)),
    }
}

/// One guest user for each runner. Every directory is ready before the first runner starts, since a runner runs job code
/// at once.
fn isolated(request: &RegistrationRequest<'_>, configs: &[String], run: &str) -> String {
    let is_sandboxed = request.route.runner_sandbox;
    let start = if is_sandboxed { "kinhin_start" } else { "kinhin_as" };
    let (mut users, mut starts) = (Vec::new(), Vec::new());
    for (index, config) in (1..).zip(configs) {
        let user = RunnerUser::new(index);
        let directory = format!("{AGENT}-{index}");
        let directories = Directories {
            agent: &directory,
            template: Some(Template {
                path: AGENT,
                program: "config.sh",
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
