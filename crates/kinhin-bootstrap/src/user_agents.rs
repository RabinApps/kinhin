//! Agents that run as [runner users](crate::runner_user) and get a secret in their environment: every forge but Gitea,
//! Forgejo and GitHub, whose agents came first and have scripts of their own.

use kinhin_domain::Secret;

use crate::quote::shell_quote;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX, Template};
use crate::template::render;

const START: &str = include_str!("scripts/runner-user/start.sh");
const START_COMMAND: &str = include_str!("scripts/runner-user/start-command.sh");
const RUN: &str = include_str!("scripts/runner-user/run.sh");
const LOGGED: &str = include_str!("scripts/runner-user/logged.sh");
const WITH_SECRET: &str = include_str!("scripts/runner-user/with-secret.sh");
/// Ends an agent and everything it started, from the process id it noted. A signal to the job of the script's own shell
/// would only reach the shell around the agent.
const STOP_TREE: &str = include_str!("scripts/runner-user/stop-tree.sh").trim_ascii_end();
const START_CHECK: &str = include_str!("scripts/runner-user/start-check.sh");
const SANDBOXED: &str = include_str!("scripts/sandboxed/agents.sh");
const SANDBOXED_USER: &str = include_str!("scripts/sandboxed/user.sh");
const SANDBOXED_START: &str = include_str!("scripts/sandboxed/start.sh");
const SANDBOXED_START_WITH_SECRET: &str = include_str!("scripts/sandboxed/start-with-secret.sh");
const SANDBOXED_START_CHECK: &str = include_str!("scripts/sandboxed/start-check.sh");

/// An agent that runs as a runner user in a directory of its own, which holds its log and its process id.
pub(crate) struct UserAgent {
    index: usize,
    user: RunnerUser,
    pub(crate) directory: String,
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

    /// The same with a copy of `template` in the directory, and `work` for the jobs.
    pub(crate) fn set_up_copy_script(&self, template: Template<'_>, work: Option<&str>, sudo: bool) -> String {
        let directories = Directories {
            agent: &self.directory,
            template: Some(template),
            work,
        };
        self.user.set_up_script(&directories, sudo)
    }

    /// See [`RunnerUser::lock_registration_script`].
    pub(crate) fn lock_registration_script(&self) -> String {
        self.user.lock_registration_script()
    }

    pub(crate) fn user(&self) -> &str {
        self.user.name()
    }

    /// Runs `command` (Bash, with `arguments` as its `$1`, `$2`, …) as the user and waits for it. When it fails, the
    /// script ends with `failure` and the end of the log.
    pub(crate) fn run_script(
        &self,
        command: &str,
        arguments: &[&str],
        secret: UserSecret<'_>,
        failure: &str,
    ) -> String {
        let (prepare, invocation) = self.invocation(|command| command, command, arguments, Some(secret));
        render(
            RUN,
            &[
                ("prepare", &prepare),
                ("invocation", &invocation),
                ("failure", &shell_quote(failure)),
                ("user", self.user.name()),
                ("log", &shell_quote(self.log)),
            ],
        )
    }

    /// Leaves `command` running as the user, as [`run_script`](Self::run_script) runs it. `nohup` fails under `sudo` on
    /// macOS, so the command ignores the signal itself.
    pub(crate) fn start_script(&self, command: &str, arguments: &[&str], secret: Option<UserSecret<'_>>) -> String {
        let pid_file = shell_quote(self.pid_file);
        let start = |command: String| render(START_COMMAND, &[("pid_file", &pid_file), ("command", &command)]);
        let (prepare, invocation) = self.invocation(start, command, arguments, secret);
        render(
            START,
            &[
                ("prepare", &prepare),
                ("invocation", &invocation),
                ("index", &self.index.to_string()),
                ("pid_file", &pid_file),
            ],
        )
    }

    /// What has to be done before `command` can run as the user, and the line that runs it. The user opens the log
    /// itself, since nobody else may write into its directory.
    ///
    /// The secret is a variable of the shell that runs the command. It gets there in a file which is gone before the
    /// command begins.
    fn invocation(
        &self,
        around: impl FnOnce(String) -> String,
        command: &str,
        arguments: &[&str],
        secret: Option<UserSecret<'_>>,
    ) -> (String, String) {
        let mut prepare = format!("cd {}", shell_quote(&self.directory));
        let mut command = command.to_owned();
        let mut arguments: Vec<_> = arguments.iter().copied().map(shell_quote).collect();
        if let Some((variable, secret)) = secret {
            let path = format!("{}/.kinhin-secret", self.directory);
            prepare.push('\n');
            prepare += &self.user.secret_file_script(&shell_quote(secret.expose()), &path);
            command = render(WITH_SECRET, &[("variable", variable), ("command", &command)]);
            arguments.insert(0, shell_quote(&path));
        }
        let command = render(LOGGED, &[("log", &shell_quote(self.log)), ("command", &command)]);
        let mut line = format!(
            "kinhin_as {} /bin/bash -c {} bash ",
            self.user.name(),
            shell_quote(&around(command))
        );
        for argument in arguments {
            line += &argument;
            line.push(' ');
        }
        (prepare, line + ">/dev/null 2>&1 </dev/null")
    }
}

/// The variable a command finds its secret in, and the secret.
pub(crate) type UserSecret<'a> = (&'a str, &'a Secret<String>);

/// What it means when an agent has ended by the time it is looked at.
#[derive(Clone, Copy)]
pub(crate) enum EarlyEnd {
    /// One that ended well did its one job already.
    FailsOnError,
    /// The agent is to stay, so it should not have ended at all.
    Fails,
}

/// Gives the agents five seconds, then fails the script when one has ended as it should not: its log says why, and the
/// others are stopped.
pub(crate) fn start_check_script(agents: &[UserAgent], early_end: EarlyEnd) -> String {
    let failed = match early_end {
        EarlyEnd::FailsOnError => "[ \"$kinhin_status\" -ne 0 ]",
        EarlyEnd::Fails => "true",
    };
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
                ("failed", failed),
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
    /// The line that leaves it running, in its own directory.
    pub(crate) start: String,
}

impl SandboxedAgent {
    /// Agent `index`, counted from 1, that runs `command` (Bash, with `arguments` as its `$1`, `$2`, …) as a runner user
    /// in namespaces of its own. It reads `secret`, a shell word, from its standard input. That comes from a builtin of
    /// the shell over a pipe, so no argument and no file holds it.
    pub(crate) fn new(index: usize, name: String, secret: &str, command: &str, arguments: &[&str]) -> Self {
        let user = RunnerUser::new(index);
        let values = [
            ("secret", secret),
            ("user", user.name()),
            ("command", &shell_quote(command)),
            ("arguments", &words(arguments.iter().copied())),
        ];
        Self {
            name,
            start: render(SANDBOXED_START_WITH_SECRET, &values),
        }
    }
}

/// Starts each agent in a fresh directory with a copy of `files`, the arguments of `cp`.
///
/// A directory is removed and filled while root owns it, and handed over after that: nothing an earlier runner left
/// survives, and root never writes through a link that a runner user made. All are ready before the first agent starts.
///
/// With `log`, the file in the directory that an agent writes to, the script waits five seconds and fails when an agent
/// has ended with an error by then.
pub(crate) fn sandboxed_script(files: &str, agents: &[SandboxedAgent], log: Option<&str>) -> String {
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
                ("files", files),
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
                ("start", &agent.start),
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
pub(crate) fn words<'a>(values: impl Iterator<Item = &'a str>) -> String {
    values.map(shell_quote).collect::<Vec<_>>().join(" ")
}
