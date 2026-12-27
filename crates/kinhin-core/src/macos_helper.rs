//! What only Apple's own calls can do, asked of a small program beside kinhin that is written in Swift:
//! `docs/plans/rust-flutter/09-macos-helper.md` says which calls these are, and the protocol.
//!
//! Without that program nothing runs in the sandbox on a Mac: a run has to give up `launchd`, and what it leaves behind has to
//! be found and ended.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::Secret;
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use crate::command::{Command, CommandRunner};

/// The name of the program. It is in the folder of kinhin itself.
pub const HELPER_NAME: &str = "kinhin-macos-helper";
/// The version of the protocol that this kinhin speaks.
pub const HELPER_PROTOCOL: u32 = 1;
/// Ending a run takes the helper at most eight seconds.
const LONGEST: Duration = Duration::from_secs(30);
/// An answer is a line of text.
const ANSWER: usize = 1024 * 1024;

/// Why the helper did not do what it was asked.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum HelperError {
    /// It is not there, or did not answer.
    #[error("the helper of kinhin for macOS cannot be used: {0}")]
    Unusable(String),
    /// It speaks another version of the protocol.
    #[error(
        "the helper of kinhin for macOS speaks version {0} of its protocol, and this kinhin needs {HELPER_PROTOCOL}"
    )]
    OtherProtocol(u32),
    /// It says no.
    #[error("the helper of kinhin for macOS failed: {message} ({code})")]
    Failed {
        /// The same in every version.
        code: String,
        /// For people.
        message: String,
    },
}

/// What the sandbox asks of the helper.
#[async_trait]
pub trait MacHelper: Send + Sync {
    /// Whether it works and speaks our protocol. Returns its version.
    async fn ping(&self) -> Result<String, HelperError>;

    /// Ends every process of this user that may read the file `inside` and not the file `outside`, which only those of one run
    /// can. Returns how many there were, once a while has passed without a new one.
    async fn end_run(&self, inside: &Path, outside: &Path) -> Result<usize, HelperError>;
}

/// The program itself. It is started for each question, with that on its standard input.
pub struct HelperProcess {
    /// Where it is.
    pub program: PathBuf,
    /// Starts it.
    pub commands: Arc<dyn CommandRunner>,
}

impl HelperProcess {
    /// The one beside `kinhin`, which has to be a path without links.
    #[must_use]
    pub fn beside(kinhin: &Path, commands: Arc<dyn CommandRunner>) -> Self {
        Self {
            program: kinhin.with_file_name(HELPER_NAME),
            commands,
        }
    }

    async fn call<T: DeserializeOwned>(&self, method: &str, parameters: Value) -> Result<T, HelperError> {
        let request = json!({"protocol": HELPER_PROTOCOL, "id": 1, "method": method, "params": parameters});
        let command = Command {
            input: Some(Secret::new(format!("{request}\n").into_bytes())),
            timeout: LONGEST,
            output_limit: Some(ANSWER),
            ..Command::new(&self.program, ["rpc"])
        };
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        let result = result.map_err(|error| HelperError::Unusable(error.to_string()))?;
        parse(&result.stdout).unwrap_or_else(|| {
            let why = format!("{} gave no answer (exit {})", self.program.display(), result.exit_code);
            Err(HelperError::Unusable(why))
        })
    }
}

/// `None` when it is no answer to our question.
fn parse<T: DeserializeOwned>(answer: &str) -> Option<Result<T, HelperError>> {
    let answer: Answer = serde_json::from_str(answer).ok()?;
    if answer.protocol != HELPER_PROTOCOL {
        return Some(Err(HelperError::OtherProtocol(answer.protocol)));
    }
    match (answer.id, answer.result, answer.error) {
        (1, Some(result), None) => serde_json::from_value(result).ok().map(Ok),
        (1, None, Some(Refusal { code, message })) => Some(Err(HelperError::Failed { code, message })),
        _ => None,
    }
}

#[derive(Deserialize)]
struct Answer {
    protocol: u32,
    #[serde(default)]
    id: u32,
    result: Option<Value>,
    error: Option<Refusal>,
}

#[derive(Deserialize)]
struct Refusal {
    code: String,
    message: String,
}

#[derive(Deserialize)]
struct Pong {
    version: String,
}

/// Of `sandbox.check` with `end`.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Ended {
    processes: Vec<u32>,
    /// Whether it stopped because it found nothing any more, and not because its time was over.
    is_complete: bool,
}

#[async_trait]
impl MacHelper for HelperProcess {
    async fn ping(&self) -> Result<String, HelperError> {
        let pong: Result<Pong, _> = self.call("ping", json!({})).await;
        pong.map(|pong| pong.version)
    }

    async fn end_run(&self, inside: &Path, outside: &Path) -> Result<usize, HelperError> {
        let marks = json!({"readable": text(inside), "unreadable": text(outside), "end": true});
        let ended: Ended = self.call("sandbox.check", marks).await?;
        if !ended.is_complete {
            let (code, message) = ("notComplete".to_owned(), "a run keeps starting processes".to_owned());
            return Err(HelperError::Failed { code, message });
        }
        Ok(ended.processes.len())
    }
}

/// `path` for the helper. One that is no Unicode gives nothing, which it refuses as no absolute path: a similar path would name
/// another file.
fn text(path: &Path) -> &str {
    path.to_str().unwrap_or_default()
}

/// Becomes the program that `arguments` start with, without a connection to `launchd`. The helper beside `kinhin` does it: only
/// a process itself can give that up. It returns only when that does not work, with the reason.
#[cfg(unix)]
#[must_use]
pub fn detach(kinhin: &Path, arguments: &[std::ffi::OsString]) -> String {
    use std::os::unix::process::CommandExt;

    let is_absolute = arguments
        .first()
        .is_some_and(|program| Path::new(program).is_absolute());
    if !is_absolute {
        return "sandbox detach takes the full path of a program".to_owned();
    }
    let helper = kinhin.with_file_name(HELPER_NAME);
    let error = std::process::Command::new(&helper).arg("detach").args(arguments).exec();
    format!(
        "{} cannot be started ({error}), and without it a run keeps its connection to launchd",
        helper.display()
    )
}

#[cfg(test)]
mod tests {
    use std::sync::Mutex;

    use kinhin_domain::ShellResult;

    use super::*;
    use crate::command::{CommandError, OnText};

    /// Gives the same answer each time, and keeps what it was asked.
    #[derive(Default)]
    struct Program {
        answer: Option<String>,
        asked: Mutex<Vec<(Command, String)>>,
    }

    #[async_trait]
    impl CommandRunner for Program {
        async fn stream(
            &self,
            command: &Command,
            _: &CancellationToken,
            _: &mut OnText<'_>,
        ) -> Result<ShellResult, CommandError> {
            let input = command.input.as_ref().unwrap().expose().clone();
            let asked = (command.clone(), String::from_utf8(input).unwrap());
            self.asked.lock().unwrap().push(asked);
            let answer = self.answer.clone().ok_or(CommandError::Cancelled)?;
            Ok(ShellResult {
                stdout: answer,
                ..ShellResult::default()
            })
        }
    }

    fn helper(answer: Option<&str>) -> (Arc<Program>, HelperProcess) {
        let program = Arc::new(Program {
            answer: answer.map(str::to_owned),
            ..Program::default()
        });
        let helper = HelperProcess::beside(Path::new("/app/bin/kinhin"), program.clone());
        (program, helper)
    }

    #[tokio::test]
    async fn a_question_is_one_line_of_json() {
        let (program, helper) = helper(Some(r#"{"protocol":1,"id":1,"result":{"version":"2.0"}}"#));
        assert_eq!(helper.ping().await.as_deref(), Ok("2.0"));
        let asked = program.asked.lock().unwrap().pop().unwrap();
        assert_eq!(asked.0.program, Path::new("/app/bin").join(HELPER_NAME));
        assert_eq!(asked.0.arguments, ["rpc"]);
        let question: Value = serde_json::from_str(asked.1.strip_suffix('\n').unwrap()).unwrap();
        assert_eq!(
            question,
            json!({"protocol": 1, "id": 1, "method": "ping", "params": {}})
        );
    }

    #[tokio::test]
    async fn the_processes_of_a_run_are_told_by_two_files() {
        let answer = r#"{"protocol":1,"id":1,"result":{"processes":[7,8],"isComplete":true}}"#;
        let (program, asked) = helper(Some(answer));
        assert_eq!(asked.end_run(Path::new("/r/marker"), Path::new("/o")).await, Ok(2));
        let line = program.asked.lock().unwrap().pop().unwrap().1;
        let question: Value = serde_json::from_str(&line).unwrap();
        assert_eq!(question["method"], "sandbox.check");
        let expected = json!({"readable": "/r/marker", "unreadable": "/o", "end": true});
        assert_eq!(question["params"], expected);
        let (_, busy) = helper(Some(&answer.replace("true", "false")));
        let why = busy
            .end_run(Path::new("/r"), Path::new("/o"))
            .await
            .unwrap_err()
            .to_string();
        assert!(why.contains("keeps starting processes"), "{why}");
    }

    #[tokio::test]
    async fn anything_but_a_clear_answer_is_an_error() {
        for (answer, expected) in [
            (None, "cannot be used: "),
            (Some(""), "gave no answer (exit 0)"),
            (
                Some(r#"{"protocol":1,"id":2,"result":{"version":"1"}}"#),
                "gave no answer",
            ),
            (Some(r#"{"protocol":1,"id":1,"result":{}}"#), "gave no answer"),
            (Some(r#"{"protocol":1,"id":1}"#), "gave no answer"),
            (
                Some(r#"{"protocol":2}"#),
                "speaks version 2 of its protocol, and this kinhin needs 1",
            ),
            (
                Some(r#"{"protocol":1,"id":1,"error":{"code":"unknownMethod","message":"no"}}"#),
                "failed: no (unknownMethod)",
            ),
        ] {
            let why = helper(answer).1.ping().await.unwrap_err().to_string();
            assert!(why.contains(expected), "{why}");
            let ended = helper(answer).1.end_run(Path::new("/r"), Path::new("/o")).await;
            assert!(ended.is_err(), "{why}");
        }
    }

    #[cfg(unix)]
    #[test]
    fn without_the_helper_nothing_is_started() {
        let refusal = |arguments: &[&str]| {
            let arguments: Vec<_> = arguments.iter().map(Into::into).collect();
            detach(Path::new("/nowhere/kinhin"), &arguments)
        };
        for arguments in [&[][..], &["true"]] {
            assert!(refusal(arguments).contains("takes the full path"));
        }
        assert!(refusal(&["/usr/bin/true"]).starts_with("/nowhere/kinhin-macos-helper cannot be started"));
    }
}
