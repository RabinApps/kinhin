//! One command in a sandbox of its own, for somebody who waits for it. It is no task: no config names it, and it leaves no
//! record.
//!
//! It runs as a task with `isolation: shared` and `runtime: sandboxed` does, with the same policy: the profile `generic`, an
//! empty folder, no network. Where that sandbox does not work, nothing runs.

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_config::{MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskRuntime};
use kinhin_core::command::OnText;
use tokio::sync::mpsc::unbounded_channel;
use tokio_util::sync::CancellationToken;

use super::host::quoted;
use super::store::random_id;
use super::{Attempt, LostError, SandboxProblem, StartError, TaskProblem, TaskRunner, describe_seconds};
use crate::sandbox::{ALLOW_OWN_USER, SandboxLimit};

/// The task that it is, for the log and the variable `KINHIN_TASK`.
const NAME: &str = "command";
/// How long it takes at most, in seconds, unless someone says otherwise.
const USUAL_TIMEOUT: i64 = 30 * 60;
/// The most that someone can say.
const LONGEST_TIMEOUT: i64 = 6 * 60 * 60;
/// The most bytes of its arguments together.
const LONGEST: usize = 64 * 1024;

/// A program and its arguments, and how long it may take.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OneCommand(Task);

/// Why something is no command that can run in the sandbox.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum InvalidCommand {
    /// There is no program.
    #[error("the command is empty: its first argument is the program")]
    Empty,
    /// The shell that starts it would take this for an option of its own.
    #[error("'{0}' is no program: its name starts with '-'")]
    Option(String),
    /// No program can get such an argument.
    #[error("an argument of the command has a zero byte in it")]
    ZeroByte,
    /// It is too long.
    #[error("the arguments of the command have more than 65536 bytes")]
    TooLong,
    /// It would end at once, or nearly never.
    #[error("the time limit has to be between 1 and 21600 seconds, not {0}")]
    Timeout(i64),
    /// It needs what the sandbox does not have.
    #[error("{} is not available in the sandbox, so nothing was run", .0.summary())]
    Limit(SandboxLimit),
}

/// Why a command did not succeed.
#[derive(Clone, Debug, PartialEq, thiserror::Error)]
pub enum CommandProblem {
    /// It was cancelled, and its processes are gone.
    #[error("cancelled")]
    Cancelled,
    /// It never ran. There is no sandbox here, most often.
    #[error("{0}")]
    NotStarted(StartError),
    /// It ended with another code than 0.
    #[error("the command ended with exit code {0}")]
    Exited(i32),
    /// It took longer than these seconds. Its processes are gone.
    #[error("the command took longer than {} and was ended", describe_seconds(*.0))]
    TimedOut(i64),
    /// Nobody knows how it ended.
    #[error("the command was lost: {0}")]
    Lost(String),
    /// Something of it is still there.
    #[error("what the command left could not be removed: {0}")]
    LeftBehind(String),
}

impl CommandProblem {
    /// What the user can run in a terminal, so that it works the next time.
    #[must_use]
    pub const fn remedy(&self) -> Option<&'static str> {
        match self {
            Self::NotStarted(StartError::Refused(TaskProblem::Sandbox {
                problem: SandboxProblem::OwnUserOff {},
            })) => Some(ALLOW_OWN_USER),
            Self::Cancelled
            | Self::NotStarted(_)
            | Self::Exited(_)
            | Self::TimedOut(_)
            | Self::Lost(_)
            | Self::LeftBehind(_) => None,
        }
    }
}

impl OneCommand {
    /// `arguments`, the program first, for no longer than `timeout` seconds.
    ///
    /// # Errors
    ///
    /// When that cannot run.
    pub fn new(arguments: &[String], timeout: Option<i64>) -> Result<Self, InvalidCommand> {
        let program = arguments.first().filter(|program| !program.is_empty());
        let program = program.ok_or(InvalidCommand::Empty)?;
        if program.starts_with('-') {
            return Err(InvalidCommand::Option(program.clone()));
        }
        if arguments.iter().any(|argument| argument.contains('\0')) {
            return Err(InvalidCommand::ZeroByte);
        }
        if arguments.iter().map(String::len).sum::<usize>() > LONGEST {
            return Err(InvalidCommand::TooLong);
        }
        let timeout = timeout.unwrap_or(USUAL_TIMEOUT);
        if !(1..=LONGEST_TIMEOUT).contains(&timeout) {
            return Err(InvalidCommand::Timeout(timeout));
        }
        // Without the quotes, between which the look at a task would not find it.
        if let Some(limit) = SandboxLimit::required_by(&arguments.join(" ")) {
            return Err(InvalidCommand::Limit(limit));
        }
        // Each is one word, in which the shell sees nothing special. With `exec` the first is always a program, and never a
        // command of the shell, such as `eval`.
        let words: Vec<_> = arguments.iter().map(|argument| quoted(argument)).collect();
        Ok(Self(Task {
            runtime: Some(TaskRuntime::Sandboxed),
            isolation: TaskIsolation::Shared,
            ..unlisted(NAME, format!("exec {}", words.join(" ")), timeout)
        }))
    }
}

/// A task that no config names, with nothing but what it runs and the most seconds that it may take.
pub(crate) fn unlisted(name: &str, run: String, timeout: i64) -> Task {
    Task {
        name: name.to_owned(),
        run,
        schedule: None,
        runtime: None,
        image: None,
        isolation: TaskIsolation::Strict,
        profile: SandboxProfile::Generic,
        timeout,
        retries: 0,
        concurrency: TaskConcurrency::Allow,
        missed: MissedRuns::Skip,
        env: BTreeMap::new(),
        secrets: BTreeMap::new(),
        network: Vec::new(),
        artifacts: Vec::new(),
        allow_read: Vec::new(),
        inspect_tls: false,
        notify: false,
    }
}

impl TaskRunner {
    /// Runs `command` in a sandbox of its own, which is gone when this returns. `on_text` gets what it prints, with the
    /// secrets in it. Cancelling ends all that it started.
    ///
    /// # Errors
    ///
    /// When it did not run, or did not succeed.
    pub async fn run_command(
        &self,
        command: &OneCommand,
        cancel: &CancellationToken,
        on_text: &mut OnText<'_>,
    ) -> Result<(), CommandProblem> {
        let task = &command.0;
        let run = random_id(&*self.os, 8);
        let run = run.map_err(|error| CommandProblem::NotStarted(StartError::Failed(error.to_string())))?;
        let attempt = Attempt {
            task: task.clone(),
            run,
            number: 1,
            environment: BTreeMap::new(),
            secrets: BTreeMap::new(),
            // A sandbox has nothing to tell while it is set up.
            notes: unbounded_channel().0,
        };
        let started = self.executor.start(attempt, cancel).await;
        let execution = started.map_err(|error| match error {
            StartError::Cancelled => CommandProblem::Cancelled,
            error => CommandProblem::NotStarted(error),
        })?;
        let stop = cancel.child_token();
        let mut running = execution.run(&stop, on_text);
        let limit = Duration::from_secs(task.timeout.unsigned_abs());
        let ended = tokio::select! {
            biased;
            ended = &mut running => Some(ended),
            () = self.wait(limit) => None,
        };
        let result = match ended {
            Some(Ok(0)) => Ok(()),
            Some(Ok(code)) => Err(CommandProblem::Exited(code)),
            Some(Err(LostError::Cancelled)) => Err(CommandProblem::Cancelled),
            Some(Err(LostError::Lost(why))) => Err(CommandProblem::Lost(why)),
            None => {
                stop.cancel();
                // Its processes are gone when this returns, and nothing else about it counts any more.
                drop((&mut running).await);
                Err(CommandProblem::TimedOut(task.timeout))
            }
        };
        drop(running);
        // Also when it was cancelled.
        execution.destroy().await.map_err(CommandProblem::LeftBehind)?;
        result
    }
}

#[cfg(test)]
mod tests {
    use std::io::ErrorKind;

    use kinhin_domain::HostOs;
    use kinhin_testkit::os::Call;

    use super::super::samples::{Bench, Script};
    use super::super::{Placement, placement};
    use super::*;

    fn command(arguments: &[&str], timeout: Option<i64>) -> Result<OneCommand, InvalidCommand> {
        let arguments: Vec<_> = arguments.iter().copied().map(str::to_owned).collect();
        OneCommand::new(&arguments, timeout)
    }

    #[test]
    fn each_argument_is_one_word_and_never_a_command() {
        let asked = command(&["echo", "a b", "; ls $(id) `id`", "it's", "", "x\ny"], None).unwrap();
        assert_eq!(asked.0.run, "exec 'echo' 'a b' '; ls $(id) `id`' 'it'\\''s' '' 'x\ny'");
        assert_eq!(asked.0.timeout, 1_800);
        assert_eq!(command(&["ls"], Some(21_600)).unwrap().0.timeout, 21_600);
    }

    #[test]
    fn it_only_ever_runs_in_the_sandbox() {
        let Task {
            network, allow_read, ..
        } = command(&["ls"], None).unwrap().0;
        assert_eq!((network.len(), allow_read.len()), (0, 0));
        for os in [HostOs::Linux, HostOs::MacOs] {
            assert_eq!(
                placement(&command(&["ls"], None).unwrap().0, os),
                Ok(Placement::Sandbox)
            );
        }
        let refused = placement(&command(&["ls"], None).unwrap().0, HostOs::Windows);
        assert!(refused.unwrap_err().to_string().starts_with("the sandbox"));
    }

    #[test]
    fn what_cannot_run_is_refused() {
        let long = "x".repeat(LONGEST);
        for (arguments, timeout, why) in [
            (&[][..], None, "the command is empty"),
            (&["", "a"], None, "the command is empty"),
            (&["-c", "ls"], None, "'-c' is no program"),
            (&["echo", "a\0b"], None, "an argument of the command has a zero byte"),
            (&["echo", &long], None, "the arguments of the command have more than"),
            (
                &["ls"],
                Some(0),
                "the time limit has to be between 1 and 21600 seconds, not 0",
            ),
            (&["ls"], Some(21_601), "the time limit has to be"),
            (
                &["codesign", "-s", "Me", "a.app"],
                None,
                "code signing with the login Keychain is not available",
            ),
        ] {
            let error = command(arguments, timeout).unwrap_err().to_string();
            assert_eq!(error.get(..why.len()), Some(why));
        }
    }

    /// How a command ends that goes like `script`, what it printed, and how many sandboxes were removed.
    async fn run(script: Script, cancel: &CancellationToken) -> (Result<(), CommandProblem>, String, usize) {
        run_on(&Bench::new([script]), cancel).await
    }

    /// The same on `bench`.
    async fn run_on(bench: &Bench, cancel: &CancellationToken) -> (Result<(), CommandProblem>, String, usize) {
        let mut printed = String::new();
        let mut on_text = |text: &str| printed.push_str(text);
        let asked = command(&["ls"], Some(60)).unwrap();
        let ended = bench.runner.run_command(&asked, cancel, &mut on_text).await;
        let destroyed = *bench.executor.destroyed.lock().unwrap();
        (ended, printed, destroyed)
    }

    #[tokio::test(start_paused = true)]
    async fn it_ends_as_its_program_does() {
        let never = CancellationToken::new();
        let prints = Script {
            prints: vec!["a".to_owned(), "b".to_owned()],
            ..Script::default()
        };
        assert_eq!(run(prints, &never).await, (Ok(()), "ab".to_owned(), 1));
        for (script, why, destroyed) in [
            (
                Script {
                    code: 3,
                    ..Script::default()
                },
                "the command ended with exit code 3",
                1,
            ),
            (
                Script {
                    lost: Some("no shell".to_owned()),
                    ..Script::default()
                },
                "the command was lost: no shell",
                1,
            ),
            (
                Script {
                    leftover: Some("busy".to_owned()),
                    ..Script::default()
                },
                "what the command left could not be removed: busy",
                1,
            ),
            (
                Script {
                    refusal: Some(StartError::NotPossible("no sandbox".to_owned())),
                    ..Script::default()
                },
                "no sandbox",
                0,
            ),
            (
                Script {
                    refusal: Some(StartError::Cancelled),
                    ..Script::default()
                },
                "cancelled",
                0,
            ),
        ] {
            let (ended, _, removed) = run(script, &never).await;
            let problem = ended.unwrap_err();
            assert_eq!((problem.to_string().as_str(), removed), (why, destroyed));
            assert_eq!(problem.remedy(), None);
        }
    }

    #[tokio::test(start_paused = true)]
    async fn it_ends_when_its_time_is_up_or_somebody_cancels_it() {
        let holds = Script {
            holds: true,
            ..Script::default()
        };
        let cancel = CancellationToken::new();
        let (ended, _, destroyed) = run(holds.clone(), &cancel).await;
        assert_eq!((ended.clone(), destroyed), (Err(CommandProblem::TimedOut(60)), 1));
        let text = "the command took longer than 1m and was ended";
        assert_eq!(ended.unwrap_err().to_string(), text);
        cancel.cancel();
        let (ended, _, destroyed) = run(holds, &cancel).await;
        assert_eq!((ended, destroyed), (Err(CommandProblem::Cancelled), 1));
    }

    #[tokio::test]
    async fn without_a_name_of_its_own_nothing_runs() {
        let bench = Bench::new([]);
        bench.os.fail(Call::Random, 1, ErrorKind::Other);
        let (ended, printed, destroyed) = run_on(&bench, &CancellationToken::new()).await;
        assert_eq!(ended.unwrap_err().remedy(), None);
        assert_eq!((printed, destroyed), (String::new(), 0));
        assert_eq!(bench.executor.attempts.lock().unwrap().len(), 0);
    }

    #[test]
    fn an_administrator_can_allow_it_on_a_mac() {
        let problem = SandboxProblem::OwnUserOff {};
        let refused = StartError::Refused(TaskProblem::Sandbox { problem });
        assert_eq!(CommandProblem::NotStarted(refused).remedy(), Some(ALLOW_OWN_USER));
    }
}
