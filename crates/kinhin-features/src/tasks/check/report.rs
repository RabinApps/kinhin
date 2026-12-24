//! What a check found. `TaskCheckReport.swift`.

use kinhin_domain::Iso8601Date;
use serde::Serialize;

use crate::tasks::{RunReason, RunStatus};

/// How many lines at the end of the log a report has.
const LINES: usize = 60;

/// What a check found.
#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CheckReport {
    /// The name of the task.
    pub task: String,
    /// The id of its run.
    #[serde(rename = "runID")]
    pub run_id: String,
    /// When the check was over.
    pub checked_at: Iso8601Date,
    /// Each program that the task calls, in their order.
    pub tools: Vec<CheckedTool>,
    /// How the run ended.
    pub run_status: RunStatus,
    /// Why it did not succeed.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub run_reason: Option<RunReason>,
    /// What the task returned.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub run_exit_code: Option<i32>,
    /// The end of what it printed.
    pub log_tail: String,
}

/// A program that the task calls.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct CheckedTool {
    /// Its name.
    pub command: String,
    /// Whether it is there.
    pub state: ToolState,
    /// The first line that it prints for `--version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
}

/// Whether a program is there.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum ToolState {
    /// It is.
    Found,
    /// It is not.
    Missing,
    /// The run ended before anyone looked.
    Unknown,
}

impl ToolState {
    /// The name in the output of the command.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Found => "found",
            Self::Missing => "missing",
            Self::Unknown => "unknown",
        }
    }
}

impl CheckReport {
    /// Whether every tool is there and the run succeeded.
    #[must_use]
    pub fn is_passed(&self) -> bool {
        self.run_status == RunStatus::Succeeded && self.having(ToolState::Found).count() == self.tools.len()
    }

    /// The result in one line.
    #[must_use]
    pub fn summary(&self) -> String {
        let missing: Vec<_> = self.having(ToolState::Missing).collect();
        let mut parts = Vec::new();
        if !missing.is_empty() {
            parts.push(format!("missing {}", missing.join(", ")));
        }
        match self.having(ToolState::Unknown).count() {
            0 => {}
            1 => parts.push("1 tool not probed".to_owned()),
            count => parts.push(format!("{count} tools not probed")),
        }
        if parts.is_empty() {
            parts.push(match self.tools.len() {
                0 => "no tools named".to_owned(),
                1 => "1 tool found".to_owned(),
                count => format!("all {count} tools found"),
            });
        }
        let run = match self.run_status {
            RunStatus::Succeeded => "succeeded".to_owned(),
            RunStatus::Failed => {
                let code = self
                    .run_exit_code
                    .map_or_else(|| "?".to_owned(), |code| code.to_string());
                format!("failed (exit {code})")
            }
            RunStatus::TimedOut => "timed out".to_owned(),
            RunStatus::Cancelled => "was cancelled".to_owned(),
            RunStatus::Skipped => "was skipped".to_owned(),
            RunStatus::Running => "is still going".to_owned(),
            RunStatus::Missed => "was missed".to_owned(),
        };
        format!("{} · the run {run}", parts.join(", "))
    }

    fn having(&self, state: ToolState) -> impl Iterator<Item = &str> {
        let tools = self.tools.iter().filter(move |tool| tool.state == state);
        tools.map(|tool| tool.command.as_str())
    }
}

/// The last lines of `log`, behind a `…` when there are more.
pub(super) fn last_lines(log: &str) -> String {
    let lines: Vec<&str> = log.split('\n').collect();
    let more = lines.len().saturating_sub(LINES);
    let tail = lines.get(more..).unwrap_or_default().join("\n");
    let tail = tail.trim_matches(['\n', '\r']);
    if more == 0 {
        tail.to_owned()
    } else {
        format!("…\n{tail}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn report(tools: &[(&str, ToolState)], status: RunStatus, code: Option<i32>) -> CheckReport {
        let tools = tools.iter().map(|(command, state)| CheckedTool {
            command: (*command).to_owned(),
            state: *state,
            version: None,
        });
        CheckReport {
            task: "t".to_owned(),
            run_id: "abc12345".to_owned(),
            checked_at: crate::tasks::samples::date(crate::tasks::samples::NOON).into(),
            tools: tools.collect(),
            run_status: status,
            run_reason: None,
            run_exit_code: code,
            log_tail: "hello".to_owned(),
        }
    }

    #[test]
    fn a_check_passes_only_with_every_tool_and_a_good_run() {
        use RunStatus::{Cancelled, Failed, Missed, Running, Skipped, Succeeded, TimedOut};
        use ToolState::{Found, Missing, Unknown};

        let cases: [(&[_], _, _, &str); 10] = [
            (
                &[("node", Found)],
                Succeeded,
                Some(0),
                "1 tool found · the run succeeded",
            ),
            (
                &[("a", Found), ("b", Found)],
                Failed,
                Some(2),
                "all 2 tools found · the run failed (exit 2)",
            ),
            (&[], Succeeded, Some(0), "no tools named · the run succeeded"),
            (
                &[("go", Missing), ("a", Found)],
                Succeeded,
                Some(0),
                "missing go · the run succeeded",
            ),
            (
                &[("a", Unknown), ("b", Unknown)],
                Failed,
                None,
                "2 tools not probed · the run failed (exit ?)",
            ),
            (
                &[("jq", Missing), ("a", Unknown)],
                TimedOut,
                None,
                "missing jq, 1 tool not probed · the run timed out",
            ),
            (&[], Cancelled, None, "no tools named · the run was cancelled"),
            (&[], Skipped, None, "no tools named · the run was skipped"),
            (&[], Running, None, "no tools named · the run is still going"),
            (&[], Missed, None, "no tools named · the run was missed"),
        ];
        let passed = cases.map(|(tools, status, code, summary)| {
            let report = report(tools, status, code);
            assert_eq!(report.summary(), summary);
            report.is_passed()
        });
        assert_eq!(passed.iter().filter(|passed| **passed).count(), 2);
        assert_eq!(
            [Found, Missing, Unknown].map(ToolState::as_str),
            ["found", "missing", "unknown"]
        );
    }

    #[test]
    fn it_is_written_as_swift_did() {
        let report = report(&[("go", ToolState::Missing)], RunStatus::Failed, Some(1));
        let expected = r#"{"task":"t","runID":"abc12345","checkedAt":"2026-06-10T12:00:00Z","tools":[{"command":"go","state":"missing"}],"runStatus":"failed","runExitCode":1,"logTail":"hello"}"#;
        assert_eq!(serde_json::to_string(&report).unwrap(), expected);
    }

    #[test]
    fn only_the_last_lines_are_shown() {
        assert_eq!(last_lines("a\nb\n"), "a\nb");
        let log: Vec<_> = (0..70).map(|line| line.to_string()).collect();
        let tail = last_lines(&log.join("\n"));
        assert!(tail.starts_with("…\n10\n11\n") && tail.ends_with("\n69"), "{tail}");
    }
}
