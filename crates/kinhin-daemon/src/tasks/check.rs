//! Checks of tasks for clients, which run beside the tasks of the schedule.

use std::collections::BTreeMap;

use kinhin_config::Task;
use kinhin_core::host;
use kinhin_domain::Secret;
use kinhin_features::tasks::{CheckProgress, CheckReport, CheckedTool, Images, ToolState, placement};
use kinhin_schema::rpc::{
    TaskCheckReply, TaskCheckReportReply, TaskCheckResult, TaskCheckResultTool, TaskCheckResultToolState,
};

use super::Tasks;
use super::answers::{reason, status};
use crate::{Answer, Refusal};

impl Tasks {
    /// The images of the config as it is now. A broken one says nothing about them.
    pub(crate) fn images(&self) -> Images {
        let config = self.config.current().ok().map(|good| good.config);
        Images::new(config.as_deref(), host::OS)
    }

    /// Starts a check of `task`. One that can run nowhere here is refused, as when someone runs it.
    pub(crate) async fn check(&self, task: Task, secrets: BTreeMap<String, Secret<String>>) -> Result<Answer, Refusal> {
        let refused = |why: String| Refusal::new(why);
        placement(&task, host::OS).map_err(|why| refused(why.to_string()))?;
        let started = self.scheduler.check(task, secrets).await;
        let id = started.map_err(|why| refused(why.to_string()))?;
        Answer::with(&TaskCheckReply { id })
    }

    pub(crate) fn check_report(&self, id: &str) -> Result<Answer, Refusal> {
        let report = match self.scheduler.check_progress(id) {
            CheckProgress::Running => None,
            CheckProgress::Done(report) => Some(on_the_wire(&report)),
            CheckProgress::Unknown => {
                let text = format!("there is no report of a check '{id}': it broke off, or the daemon was restarted");
                return Err(Refusal::new(text));
            }
        };
        Answer::with(&TaskCheckReportReply { report })
    }
}

fn on_the_wire(report: &CheckReport) -> TaskCheckResult {
    let tool = |tool: &CheckedTool| TaskCheckResultTool {
        command: tool.command.clone(),
        state: match tool.state {
            ToolState::Found => TaskCheckResultToolState::Found,
            ToolState::Missing => TaskCheckResultToolState::Missing,
            ToolState::Unknown => TaskCheckResultToolState::Unchecked,
        },
        version: tool.version.clone(),
    };
    TaskCheckResult {
        checked_at: report.checked_at,
        exit_code: report.run_exit_code.map(i64::from),
        log_tail: report.log_tail.lines().map(str::to_owned).collect(),
        passed: report.is_passed(),
        run_reason: report.run_reason.as_ref().map(reason),
        run_status: status(report.run_status),
        summary: report.summary(),
        tools: report.tools.iter().map(tool).collect(),
    }
}
