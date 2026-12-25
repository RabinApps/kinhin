//! Installing what the sandbox for tasks needs. kinhin asks for no password itself: work that takes root ends with the command
//! for a terminal.

use kinhin_domain::HostOs;
use kinhin_features::sandbox::{ALLOW_OWN_USER, INSTALL_USERS, SandboxStatus};
use tokio_util::sync::CancellationToken;

use super::work::halt;
use super::{Halt, JobOutput};
use crate::ToolInstaller;

/// Which part of the sandbox.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SandboxPart {
    /// The programs that every sandboxed task needs.
    Engine,
    /// The users of a Mac that tasks with `isolation: strict` run as.
    Users,
}

/// Installs the programs that are missing, with what `look` finds before and after.
pub(super) async fn install_engine<Looking: Future<Output = SandboxStatus> + Send>(
    look: impl Fn() -> Looking,
    installer: &ToolInstaller,
    output: &JobOutput,
    cancel: &CancellationToken,
) -> Result<(), Halt> {
    let found = look().await;
    if found.is_usable() {
        output.say("nothing is missing");
        report(&found, output);
        return Ok(());
    }
    let problem = problem(&found);
    output.say(&problem);
    let Some(command) = found.install_command else {
        // Such as a kernel that lets nobody make namespaces. No command that kinhin knows helps.
        return Err(Halt::Failed { problem, command: None });
    };
    let command = command.to_owned();
    if command.contains("sudo ") {
        let problem = format!("{problem}. Installing it takes an administrator, so run the command in a terminal");
        let command = Some(command);
        return Err(Halt::Failed { problem, command });
    }
    output.say(&format!("installing: {command}"));
    let ended = installer.run(&command, cancel).await;
    ended.map_err(|error| halt(&error, Some(command)))?;
    let found = look().await;
    if !found.is_usable() {
        let problem = self::problem(&found);
        return Err(Halt::Failed { problem, command: None });
    }
    report(&found, output);
    Ok(())
}

/// What the users of a Mac with `os` need. Making them always takes root.
pub(super) fn install_users(os: HostOs) -> Halt {
    let (problem, command) = if os == HostOs::MacOs {
        let text = "making the sandbox users takes an administrator, so run the command in a terminal";
        (text, Some(INSTALL_USERS.to_owned()))
    } else {
        ("only a Mac has sandbox users", None)
    };
    let problem = problem.to_owned();
    Halt::Failed { problem, command }
}

/// Everything that is wrong.
fn problem(found: &SandboxStatus) -> String {
    let wrong = found.checks.iter().filter(|check| !check.is_ok);
    let wrong: Vec<_> = wrong.map(|check| format!("{}: {}", check.name, check.detail)).collect();
    format!("the sandbox does not work yet: {}", wrong.join("; "))
}

/// Says that it works, and what else a Mac asks for.
fn report(found: &SandboxStatus, output: &JobOutput) {
    output.say("the sandbox works");
    if found.own_user_allowed == Some(false) {
        output.say(&format!(
            "tasks with isolation: shared need the consent of an administrator: {ALLOW_OWN_USER}"
        ));
    }
}

#[cfg(test)]
mod tests {
    use std::collections::VecDeque;
    use std::future::ready;
    use std::sync::{Arc, Mutex};

    use kinhin_core::host;
    use kinhin_core::redact::LogRedactor;
    use kinhin_features::sandbox::{Check, install_command};
    use kinhin_testkit::command::{FakeRunner, Reply};

    use super::*;

    fn found(problem: Option<&str>, command: Option<&'static str>, own_user: bool) -> SandboxStatus {
        SandboxStatus {
            checks: vec![
                Check {
                    name: "node",
                    is_ok: true,
                    detail: "24.1.0".to_owned(),
                    minimum: None,
                },
                Check {
                    name: "srt",
                    is_ok: problem.is_none(),
                    detail: problem.unwrap_or_default().to_owned(),
                    minimum: None,
                },
            ],
            install_command: command,
            profiles: None,
            own_user_allowed: Some(own_user),
        }
    }

    /// How it ends on a machine that looks like each of `looks` in turn, what it said and which commands it ran.
    async fn installed(
        looks: impl IntoIterator<Item = SandboxStatus>,
        npm: Reply,
    ) -> (Result<(), Halt>, Vec<String>, Vec<String>) {
        let runner = Arc::new(FakeRunner::new());
        runner.on("install", [Reply::says(""), npm]);
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let installer = ToolInstaller {
            host: host::facts(),
            find: Arc::new(|name| Some(format!("/opt/{name}").into())),
            runner: runner.clone(),
            redactor: redactor.clone(),
            search_path: None,
        };
        let output = JobOutput::new(redactor);
        let looks = Mutex::new(looks.into_iter().collect::<VecDeque<_>>());
        let look = || ready(looks.lock().unwrap().pop_front().unwrap());
        let ended = install_engine(look, &installer, &output, &CancellationToken::new()).await;
        let calls = runner.calls().iter().map(|call| call.join(" ")).collect();
        (ended, output.after(0).kept, calls)
    }

    fn failed(problem: &str, command: Option<&str>) -> Result<(), Halt> {
        Err(Halt::Failed {
            problem: problem.to_owned(),
            command: command.map(str::to_owned),
        })
    }

    const MISSING: &str = "the sandbox does not work yet: srt: not installed";

    #[tokio::test]
    async fn a_mac_installs_it_without_a_password() {
        let command = install_command(HostOs::MacOs);
        let missing = || found(Some("not installed"), Some(command), true);
        let (ended, said, calls) = installed([missing(), found(None, None, false)], Reply::says("")).await;
        assert_eq!(ended, Ok(()));
        let consent = format!("tasks with isolation: shared need the consent of an administrator: {ALLOW_OWN_USER}");
        let installing = format!("installing: {command}");
        assert_eq!(said, [MISSING, &installing, "the sandbox works", &consent]);
        assert_eq!(
            calls,
            [
                "/opt/brew install node ripgrep",
                "/opt/npm install -g @anthropic-ai/sandbox-runtime@0.0.83"
            ]
        );

        let (ended, _, _) = installed([missing()], Reply::fails(1, "EACCES")).await;
        let why = "npm install -g @anthropic-ai/sandbox-runtime@0.0.83 failed: EACCES";
        assert_eq!(ended, failed(why, Some(command)));
        // The commands went well, and it still does not work.
        let (ended, _, _) = installed([missing(), found(Some("too old"), None, true)], Reply::says("")).await;
        assert_eq!(ended, failed("the sandbox does not work yet: srt: too old", None));
    }

    #[tokio::test]
    async fn work_for_root_is_left_to_the_user() {
        let command = install_command(HostOs::Linux);
        let looks = [found(Some("not installed"), Some(command), true)];
        let (ended, said, calls) = installed(looks, Reply::says("")).await;
        let why = format!("{MISSING}. Installing it takes an administrator, so run the command in a terminal");
        assert_eq!(ended, failed(&why, Some(command)));
        assert_eq!((said, calls.len()), (vec![MISSING.to_owned()], 0));
        assert_eq!(
            Err(install_users(HostOs::MacOs)),
            failed(
                "making the sandbox users takes an administrator, so run the command in a terminal",
                Some(INSTALL_USERS)
            )
        );
        assert_eq!(
            Err(install_users(HostOs::Linux)),
            failed("only a Mac has sandbox users", None)
        );
    }

    #[tokio::test]
    async fn nothing_is_installed_that_does_not_help() {
        let (ended, said, calls) = installed([found(None, None, true)], Reply::says("")).await;
        assert_eq!((ended, calls.len()), (Ok(()), 0));
        assert_eq!(said, ["nothing is missing", "the sandbox works"]);
        let (ended, _, calls) = installed([found(Some("no namespaces"), None, true)], Reply::says("")).await;
        assert_eq!(ended, failed("the sandbox does not work yet: srt: no namespaces", None));
        assert_eq!(calls.len(), 0);
    }
}
