//! The Task Scheduler of Windows, through the `schtasks.exe` that comes with it.
//!
//! What `schtasks` writes is in the language of the user. So only its exit codes, numbers and XML are read.

use std::ffi::OsStr;
use std::path::PathBuf;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

const TIME_LIMIT: Duration = Duration::from_secs(30);
/// `SCHED_S_TASK_RUNNING`, which is the last result of a task while it runs.
const RUNNING: i64 = 0x4_1301;
/// Where the last result is in a row of `/Query /V /FO CSV`.
const LAST_RESULT: usize = 6;

/// Runs `schtasks`.
pub(super) struct Scheduler<'a> {
    pub(super) runner: &'a dyn CommandRunner,
    /// `SystemRoot`: the folder of Windows.
    pub(super) system_root: Option<&'a OsStr>,
}

/// Our task.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct OwnTask {
    /// All users share the names, so ours has the user in it.
    pub(super) name: String,
    /// The SID of the user.
    pub(super) user: String,
}

/// How a task is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum TaskState {
    Missing,
    Running,
    /// Someone switched it off, so it does not start at logon.
    Disabled,
    /// It waits for the next logon. Holds how it ended, if that is a number.
    Waiting(Option<i64>),
}

impl Scheduler<'_> {
    /// The task of the user that runs this, or `None` when Windows does not say who that is. `name` takes the place of the
    /// usual one.
    pub(super) async fn own_task(
        &self,
        name: Option<&str>,
        cancel: &CancellationToken,
    ) -> Result<Option<OwnTask>, CommandError> {
        let answer = self.run("whoami.exe", &["/user", "/fo", "csv", "/nh"], cancel).await?;
        Ok(sid(&answer.stdout).map(|user| OwnTask {
            name: name.map_or_else(|| format!("kinhin-daemon-{user}"), str::to_owned),
            user: user.to_owned(),
        }))
    }

    pub(super) async fn state(&self, task: &OwnTask, cancel: &CancellationToken) -> Result<TaskState, CommandError> {
        let name = task.name.as_str();
        let row = self
            .schtasks(&["/Query", "/TN", name, "/V", "/FO", "CSV", "/NH"], cancel)
            .await?;
        if !row.succeeded() {
            return Ok(TaskState::Missing);
        }
        let last_result = last_result(&row.stdout);
        if last_result == Some(RUNNING) {
            return Ok(TaskState::Running);
        }
        let definition = self.schtasks(&["/Query", "/TN", name, "/XML"], cancel).await?;
        // Of the task or of its trigger: either way it does not start.
        if definition.stdout.contains("<Enabled>false</Enabled>") {
            return Ok(TaskState::Disabled);
        }
        Ok(TaskState::Waiting(last_result))
    }

    pub(super) async fn schtasks(
        &self,
        arguments: &[&str],
        cancel: &CancellationToken,
    ) -> Result<ShellResult, CommandError> {
        self.run("schtasks.exe", arguments, cancel).await
    }

    async fn run(
        &self,
        program: &str,
        arguments: &[&str],
        cancel: &CancellationToken,
    ) -> Result<ShellResult, CommandError> {
        let windows = self.system_root.unwrap_or(OsStr::new("C:\\Windows"));
        // The full path, so that no other program with this name runs.
        let program = PathBuf::from(windows).join("System32").join(program);
        let command = Command {
            timeout: TIME_LIMIT,
            ..Command::new(program, arguments.iter().copied())
        };
        self.runner.run(&command, cancel).await
    }
}

/// The SID in what `whoami` says: `"machine\name","S-1-5-21-…"`.
fn sid(text: &str) -> Option<&str> {
    let is_sid = |part: &&str| {
        let rest = part.strip_prefix("S-1-").unwrap_or_default();
        !rest.is_empty()
            && rest
                .chars()
                .all(|character| character.is_ascii_digit() || character == '-')
    };
    text.split('"').find(is_sid)
}

/// How the task ended the last time, in the first row that `schtasks` shows about it.
fn last_result(rows: &str) -> Option<i64> {
    let row = rows.lines().find(|line| line.starts_with('"'))?;
    row.split("\",\"").nth(LAST_RESULT)?.parse().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_sid_names_the_user() {
        assert_eq!(sid("\"pc\\me\",\"S-1-5-21-1-2-1001\"\r\n"), Some("S-1-5-21-1-2-1001"));
        for text in ["", "\"pc\\me\",\"\"", "\"S-1-\"", "\"S-1-5<x>\"", "ERROR: no"] {
            assert_eq!(sid(text), None, "{text}");
        }
    }

    #[test]
    fn the_last_result_is_a_number_in_every_language() {
        let row = |result: &str| {
            format!(
                "\r\n\"PC\",\"\\kinhin\",\"N/V\",\"Wird ausgeführt\",\"Nur, interaktiv\",\"24.12.\",\"{result}\",\"me\"\r\n"
            )
        };
        assert_eq!(last_result(&row("267009")), Some(RUNNING));
        assert_eq!(last_result(&row("-2147024894")), Some(-2_147_024_894));
        for text in [row("none"), "\"PC\",\"x\"".to_owned(), String::new()] {
            assert_eq!(last_result(&text), None);
        }
    }
}
