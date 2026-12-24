//! A `docker` command that a test scripts, and that keeps what it was given over standard input.

use std::sync::{Mutex, PoisonError};

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use kinhin_testkit::command::{FakeRunner, Reply};
use tokio_util::sync::CancellationToken;

/// One command.
#[derive(Clone)]
pub struct Call {
    /// Its arguments with spaces between them.
    pub line: String,
    /// What it read.
    pub input: String,
}

/// On it every command succeeds and says nothing, unless a test says otherwise.
#[derive(Default)]
pub struct FakeDocker {
    replies: FakeRunner,
    calls: Mutex<Vec<Call>>,
}

impl FakeDocker {
    /// As [`FakeRunner::on`].
    pub fn on(&self, argument: &str, replies: impl IntoIterator<Item = Reply>) {
        self.replies.on(argument, replies);
    }

    pub fn calls(&self) -> Vec<Call> {
        self.calls.lock().unwrap_or_else(PoisonError::into_inner).clone()
    }

    /// The commands that begin with `start`.
    pub fn count(&self, start: &str) -> usize {
        self.calls().iter().filter(|call| call.line.starts_with(start)).count()
    }

    /// What went over standard input, in turn.
    pub fn inputs(&self) -> Vec<String> {
        let inputs = self.calls().into_iter().map(|call| call.input);
        inputs.filter(|input| !input.is_empty()).collect()
    }
}

#[async_trait]
impl CommandRunner for FakeDocker {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let input = command.input.as_ref().map(|input| input.expose().clone());
        let call = Call {
            line: command.arguments.join(" "),
            input: String::from_utf8(input.unwrap_or_default()).unwrap(),
        };
        self.calls.lock().unwrap_or_else(PoisonError::into_inner).push(call);
        self.replies.stream(command, cancel, on_stdout).await
    }
}
