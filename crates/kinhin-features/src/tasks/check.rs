//! Runs a task once to see whether it can run here: first a look for each of its tools, then the task itself.
//! `TaskCheck.swift`.
//!
//! It runs where the task would and with the same isolation. So it proves what no config can promise.

mod report;
mod script;

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_config::{Task, TaskConcurrency};
use kinhin_core::host;
use kinhin_domain::{HostOs, Secret, Timestamp};
use tokio_util::sync::CancellationToken;

pub use report::{CheckReport, CheckedTool, ToolState};

use super::{OnEvent, PendingRun, RunEvent, RunTrigger, TaskRunner, TaskSecrets};

/// How long a check takes at most, in seconds, unless someone says otherwise.
pub const CHECK_TIMEOUT: i64 = 10 * 60;
/// How many bytes at the end of what the run prints are kept.
const KEPT: usize = 64 * 1024;
/// The longest line in which a tool is looked for.
const LONGEST_LINE: usize = 4 * 1024;

/// Values that stand in for stored ones, such as those that the user has typed but not saved.
pub struct GivenSecrets {
    /// The values, by the name of their item.
    pub values: BTreeMap<String, Secret<String>>,
    /// Where all others are.
    pub others: Arc<dyn TaskSecrets>,
}

impl TaskSecrets for GivenSecrets {
    fn read(&self, item: &str) -> Result<Option<Secret<String>>, String> {
        let given = self.values.get(item).cloned();
        given.map_or_else(|| self.others.read(item), |value| Ok(Some(value)))
    }
}

impl TaskRunner {
    /// Checks `task`, for no longer than `timeout` seconds. The run is recorded like any other. Cancelling ends it.
    pub async fn check(
        &self,
        task: &Task,
        timeout: i64,
        cancel: &CancellationToken,
        on_event: &mut OnEvent<'_>,
    ) -> CheckReport {
        let mut printed = Printed::default();
        let mut listen = |event: RunEvent<'_>| {
            if let RunEvent::Text(text) = event {
                printed.take(text);
            }
            on_event(event);
        };
        let asked = PendingRun {
            trigger: RunTrigger::Check,
            scheduled_for: None,
        };
        let record = self
            .run(&checked(task, timeout, host::OS), asked, cancel, &mut listen)
            .await;
        let tools = script::tools_of(task, host::OS).into_iter();
        CheckReport {
            task: record.task,
            run_id: record.id,
            checked_at: Timestamp::from(self.clock.wall()).into(),
            tools: tools.map(|command| printed.tool(command)).collect(),
            run_status: record.status,
            run_reason: record.reason,
            run_exit_code: record.exit_code,
            log_tail: report::last_lines(&printed.end),
        }
    }
}

/// The task as a check runs it: once, and with nobody to hear of it.
fn checked(task: &Task, timeout: i64, host: HostOs) -> Task {
    Task {
        run: script::script(task, host),
        retries: 0,
        artifacts: Vec::new(),
        concurrency: TaskConcurrency::Allow,
        notify: false,
        timeout: task.timeout.min(timeout),
        ..task.clone()
    }
}

/// What the run has printed.
#[derive(Default)]
struct Printed {
    /// The tools that were looked for.
    tools: BTreeMap<String, CheckedTool>,
    /// The task itself runs. What it prints says nothing about the tools, whatever it looks like.
    is_started: bool,
    /// The start of a line.
    line: String,
    end: String,
}

impl Printed {
    fn take(&mut self, text: &str) {
        self.end.push_str(text);
        // Not with every piece: each cut moves the rest of the text.
        if self.end.len() > 2 * KEPT {
            shorten(&mut self.end, KEPT);
        }
        if self.is_started {
            return;
        }
        self.line.push_str(text);
        let lines = std::mem::take(&mut self.line);
        let (whole, rest) = lines.rsplit_once('\n').unwrap_or(("", &lines));
        for line in whole.lines() {
            if line == script::STARTED {
                self.is_started = true;
                return;
            }
            let tool = script::read_line(line).into_iter();
            self.tools.extend(tool.map(|tool| (tool.command.clone(), tool)));
        }
        rest.clone_into(&mut self.line);
        shorten(&mut self.line, LONGEST_LINE);
    }

    /// What was found out about `command`.
    fn tool(&self, command: String) -> CheckedTool {
        self.tools.get(&command).cloned().unwrap_or(CheckedTool {
            command,
            state: ToolState::Unknown,
            version: None,
        })
    }
}

/// Leaves only the last `length` bytes.
fn shorten(text: &mut String, length: usize) {
    let cut = text.ceil_char_boundary(text.len().saturating_sub(length));
    text.drain(..cut);
}

#[cfg(test)]
mod tests;
