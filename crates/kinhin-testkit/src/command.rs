//! A machine whose commands a test scripts: nothing is started.

use std::collections::VecDeque;
use std::fmt;
use std::io;
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

use crate::control::lock;

/// What a command does.
#[derive(Clone, Debug)]
pub enum Reply {
    /// It ends like this.
    Ends(ShellResult),
    /// There is no such program.
    Missing,
    /// It runs until it is cancelled.
    Hangs,
    /// It does something, such as writing a file, and then what that says.
    Does(Stand),
}

/// Stands in for a program.
#[derive(Clone)]
pub struct Stand(Arc<dyn Fn(&Command) -> Reply + Send + Sync>);

impl fmt::Debug for Stand {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Stand")
    }
}

impl Reply {
    /// It does `work`.
    pub fn does(work: impl Fn(&Command) -> Reply + Send + Sync + 'static) -> Self {
        Self::Does(Stand(Arc::new(work)))
    }

    /// It succeeds, and writes `stdout`.
    pub fn says(stdout: impl Into<String>) -> Self {
        Self::Ends(ShellResult {
            stdout: stdout.into(),
            ..ShellResult::default()
        })
    }

    /// It ends with `exit_code`, and writes `stderr`.
    pub fn fails(exit_code: i32, stderr: impl Into<String>) -> Self {
        Self::Ends(ShellResult {
            exit_code,
            stderr: stderr.into(),
            ..ShellResult::default()
        })
    }
}

/// Runs no command, but answers as if. `FakeShell` in Swift.
#[derive(Debug, Default)]
pub struct FakeRunner {
    /// By an argument of the command.
    replies: Mutex<Vec<(String, VecDeque<Reply>)>>,
    calls: Mutex<Vec<Vec<String>>>,
}

impl FakeRunner {
    /// A machine on which every command succeeds and says nothing.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Commands with `argument` get these replies in turn, and the last one again and again. When several match, those that
    /// were set first count.
    pub fn on(&self, argument: &str, replies: impl IntoIterator<Item = Reply>) {
        let replies = replies.into_iter().collect();
        lock(&self.replies).push((argument.to_owned(), replies));
    }

    /// The program and arguments of every command so far.
    #[must_use]
    pub fn calls(&self) -> Vec<Vec<String>> {
        lock(&self.calls).clone()
    }

    fn reply(&self, command: &Command) -> Reply {
        let mut replies = lock(&self.replies);
        let scripted = replies
            .iter_mut()
            .find(|(argument, _)| command.arguments.contains(argument));
        let reply = scripted.and_then(|(_, replies)| {
            let next = replies.pop_front();
            if replies.is_empty() {
                replies.extend(next.clone());
            }
            next
        });
        let mut reply = reply.unwrap_or_else(|| Reply::says(""));
        drop(replies);
        while let Reply::Does(Stand(work)) = &reply {
            reply = work(command);
        }
        reply
    }
}

#[async_trait]
impl CommandRunner for FakeRunner {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let program = command.program.display().to_string();
        let line = [program].into_iter().chain(command.arguments.iter().cloned()).collect();
        lock(&self.calls).push(line);
        match self.reply(command) {
            Reply::Ends(result) => {
                on_stdout(&result.stdout);
                Ok(result)
            }
            // One that does something was asked already.
            Reply::Does(_) | Reply::Missing => Err(CommandError::Launch {
                program: command.program.clone(),
                source: io::Error::new(io::ErrorKind::NotFound, "No such file or directory (os error 2)"),
            }),
            Reply::Hangs => {
                cancel.cancelled().await;
                Err(CommandError::Cancelled)
            }
        }
    }
}
