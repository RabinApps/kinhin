//! Agents that run as [runner users](crate::runner_user) and get a secret in their environment: the forges whose agent is
//! one program that needs no registration step.

use kinhin_domain::Secret;

use crate::quote::shell_quote;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX};
use crate::template::render;

const START: &str = include_str!("scripts/runner-user/start.sh");
const START_COMMAND: &str = include_str!("scripts/runner-user/start-command.sh");
/// Ends an agent and everything it started, from the process id it noted. A signal to the job of the script's own shell
/// would only reach the shell around the agent.
const STOP_TREE: &str = include_str!("scripts/runner-user/stop-tree.sh").trim_ascii_end();
const START_CHECK: &str = include_str!("scripts/runner-user/start-check.sh");
const SANDBOXED: &str = include_str!("scripts/sandboxed/agents.sh");
const SANDBOXED_USER: &str = include_str!("scripts/sandboxed/user.sh");
const SANDBOXED_START: &str = include_str!("scripts/sandboxed/start.sh");
const SANDBOXED_START_CHECK: &str = include_str!("scripts/sandboxed/start-check.sh");

/// An agent that runs as a runner user in a directory of its own, which holds its log and its process id.
pub(crate) struct UserAgent {
    index: usize,
    user: RunnerUser,
    directory: String,
    /// What the message about an agent that died calls it.
    pub(crate) label: String,
    pub(crate) log: &'static str,
    pub(crate) pid_file: &'static str,
}

impl UserAgent {
    /// Agent `index`, counted from 1, in `directory`, a plain path of kinhin's own.
    pub(crate) fn new(
        index: usize,
        directory: String,
        label: String,
        log: &'static str,
        pid_file: &'static str,
    ) -> Self {
        Self {
            index,
            user: RunnerUser::new(index),
            directory,
            label,
            log,
            pid_file,
        }
    }

    /// Makes the user and the directory.
    pub(crate) fn set_up_script(&self, sudo: bool) -> String {
        set_up_script(&self.user, &self.directory, sudo)
    }

    /// Leaves `command` (Bash, with `arguments` as its `$1`, `$2`, …) running as the user. The secret is a variable of
    /// that shell, and gets there in a file which is gone before the command begins. `nohup` fails under `sudo` on
    /// macOS, so the command ignores the signal itself.
    pub(crate) fn start_script(&self, command: &str, arguments: &[&str], secret: (&str, &Secret<String>)) -> String {
        let (variable, secret) = secret;
        let secret_file = format!("{}/.kinhin-secret", self.directory);
        let pid_file = shell_quote(self.pid_file);
        let command = render(
            START_COMMAND,
            &[
                ("pid_file", &pid_file),
                ("log", &shell_quote(self.log)),
                ("variable", variable),
                ("command", command),
            ],
        );
        let secret = shell_quote(secret.expose());
        render(
            START,
            &[
                ("index", &self.index.to_string()),
                ("user", self.user.name()),
                ("directory", &shell_quote(&self.directory)),
                ("write_secret", &self.user.secret_file_script(&secret, &secret_file)),
                ("secret_file", &shell_quote(&secret_file)),
                ("command", &shell_quote(&command)),
                ("arguments", &words(arguments.iter().copied())),
                ("pid_file", &pid_file),
            ],
        )
    }
}

/// Gives the agents five seconds, then fails the script when one has ended with an error: its log says why, and the
/// others are stopped. One that has ended well already did its one job.
pub(crate) fn start_check_script(agents: &[UserAgent]) -> String {
    let stops = agents.iter().map(|agent| {
        format!(
            "kinhin_as {} /bin/sh -c {} sh \"$kinhin_pid_file_{}\" >/dev/null 2>&1 || true",
            agent.user.name(),
            shell_quote(STOP_TREE),
            agent.index
        )
    });
    let stops: Vec<_> = stops.collect();
    let mut script = format!("kinhin_stop_agents() {{\n{}\n}}\nsleep 5", stops.join("\n"));
    for agent in agents {
        script.push('\n');
        script += &render(
            START_CHECK,
            &[
                ("index", &agent.index.to_string()),
                ("user", agent.user.name()),
                (
                    "exited",
                    &shell_quote(&format!("{} exited during start-up, status ", agent.label)),
                ),
                ("directory", &shell_quote(&agent.directory)),
                ("log", &shell_quote(agent.log)),
            ],
        );
    }
    script
}

/// An agent under `runner_sandbox`.
pub(crate) struct SandboxedAgent {
    pub(crate) name: String,
    /// What the agent reads from its standard input, as a shell word.
    pub(crate) secret: String,
    /// What the command gets as `$1`, `$2`, ….
    pub(crate) arguments: Vec<String>,
}

/// Runs `command` once for each agent, as a runner user in namespaces of its own and in a fresh directory with a copy
/// of `program`. The secret comes from a builtin of the shell over a pipe, so no argument and no file holds it.
///
/// A directory is removed and filled while root owns it, and handed over after that: nothing an earlier runner left
/// survives, and root never writes through a link that a runner user made. All are ready before the first agent starts.
///
/// With `log`, the file in the directory that an agent writes to, the script waits five seconds and fails when an agent
/// has ended with an error by then.
pub(crate) fn sandboxed_script(program: &str, command: &str, agents: &[SandboxedAgent], log: Option<&str>) -> String {
    let count = agents.len().to_string();
    let mut users = String::new();
    let mut starts = String::new();
    let mut checks = String::new();
    for (offset, agent) in agents.iter().enumerate() {
        let user = RunnerUser::new(offset + 1);
        let directory = format!("/opt/kinhin-runners/{}", shell_quote(&agent.name));
        users += &render(
            SANDBOXED_USER,
            &[
                ("index", &(offset + 1).to_string()),
                ("count", &count),
                ("user", user.name()),
                ("directory", &directory),
                ("program", program),
                (
                    "set_up",
                    &set_up_script(&user, &format!("/opt/kinhin-runners/{}", agent.name), false),
                ),
            ],
        );
        users.push('\n');
        starts += &render(
            SANDBOXED_START,
            &[
                ("directory", &directory),
                ("secret", &agent.secret),
                ("user", user.name()),
                ("command", &shell_quote(command)),
                ("arguments", &words(agent.arguments.iter().map(String::as_str))),
                ("offset", &offset.to_string()),
            ],
        );
        starts.push('\n');
        if let Some(log) = log {
            let values = [
                ("offset", &*offset.to_string()),
                ("name", &shell_quote(&agent.name)),
                ("directory", &directory),
                ("log", log),
            ];
            checks += if checks.is_empty() { "sleep 5\n" } else { "" };
            checks += &render(SANDBOXED_START_CHECK, &values);
            checks.push('\n');
        }
    }
    render(
        SANDBOXED,
        &[
            ("prelude", PRELUDE),
            ("sandbox", SANDBOX),
            ("users", &users),
            ("starts", &starts),
            ("checks", &checks),
            ("count", &count),
        ],
    )
}

fn set_up_script(user: &RunnerUser, directory: &str, sudo: bool) -> String {
    let directories = Directories {
        agent: directory,
        template: None,
        work: None,
    };
    user.set_up_script(&directories, sudo)
}

/// `values` as shell words.
fn words<'a>(values: impl Iterator<Item = &'a str>) -> String {
    values.map(shell_quote).collect::<Vec<_>>().join(" ")
}
