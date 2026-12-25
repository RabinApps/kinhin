//! What `workflow test --json` prints. The keys are those of `LocalRunReport.swift`.

use std::fmt::Write;
use std::path::MAIN_SEPARATOR;
use std::time::Duration;

use kinhin_domain::Timestamp;
use kinhin_features::workflow::{JobReport, StepReport, WorkflowReport};
use serde::Serialize;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct ReportDocument<'a> {
    workflow_path: String,
    workflow_name: &'a str,
    working_directory: String,
    started_at: String,
    finished_at: String,
    jobs: Vec<JobDocument<'a>>,
    notices: &'a [String],
    outcome: &'static str,
    unsupported_skips: Vec<String>,
}

/// What a job and a step have in common.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ItemDocument<'a> {
    name: &'a str,
    state: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    started_at: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    finished_at: Option<String>,
    /// In seconds.
    #[serde(skip_serializing_if = "Option::is_none")]
    duration: Option<f64>,
    notices: &'a [String],
    skipped_as_unsupported: bool,
}

#[derive(Serialize)]
struct JobDocument<'a> {
    id: &'a str,
    #[serde(flatten)]
    item: ItemDocument<'a>,
    steps: Vec<StepDocument<'a>>,
}

#[derive(Serialize)]
struct StepDocument<'a> {
    #[serde(flatten)]
    item: ItemDocument<'a>,
    #[serde(skip_serializing_if = "Option::is_none")]
    output: Option<&'a str>,
}

impl<'a> ReportDocument<'a> {
    pub(super) fn new(report: &'a WorkflowReport) -> Self {
        Self {
            workflow_path: file_url(&report.path.to_string_lossy()),
            workflow_name: &report.name,
            working_directory: report.folder.display().to_string(),
            started_at: report.started_at.to_iso8601(),
            finished_at: report.finished_at.to_iso8601(),
            jobs: report.jobs.iter().map(job).collect(),
            notices: &report.notices,
            outcome: report.outcome().as_str(),
            unsupported_skips: report.unsupported(),
        }
    }
}

fn job(job: &JobReport) -> JobDocument<'_> {
    JobDocument {
        id: &job.id,
        item: ItemDocument {
            name: &job.name,
            state: job.state.as_str(),
            started_at: job.started_at.map(Timestamp::to_iso8601),
            finished_at: job.finished_at.map(Timestamp::to_iso8601),
            duration: job.duration.as_ref().map(Duration::as_secs_f64),
            notices: &job.notices,
            skipped_as_unsupported: job.is_unsupported,
        },
        steps: job.steps.iter().map(step).collect(),
    }
}

fn step(step: &StepReport) -> StepDocument<'_> {
    StepDocument {
        item: ItemDocument {
            name: &step.name,
            state: step.state.as_str(),
            started_at: step.started_at.map(Timestamp::to_iso8601),
            finished_at: step.finished_at.map(Timestamp::to_iso8601),
            duration: step.duration.as_ref().map(Duration::as_secs_f64),
            notices: &step.notices,
            skipped_as_unsupported: step.is_unsupported,
        },
        output: step.output.as_deref(),
    }
}

/// The address of a file, as Swift writes it.
fn file_url(path: &str) -> String {
    let path = path.replace(MAIN_SEPARATOR, "/");
    // That of Windows begins with a drive.
    let start = if path.starts_with('/') { "file://" } else { "file:///" };
    path.bytes().fold(start.to_owned(), |mut url, byte| {
        if byte.is_ascii_alphanumeric() || b"/-._~:@!$&'()*+,=".contains(&byte) {
            url.push(char::from(byte));
        } else {
            // A text takes all that is written to it.
            write!(url, "%{byte:02X}").ok();
        }
        url
    })
}

#[cfg(test)]
mod tests {
    use kinhin_domain::PipelineStepState;
    use serde_json::json;

    use super::*;

    #[test]
    fn a_report_has_the_keys_of_swift() {
        let now = Timestamp::parse_iso8601("2026-06-10T12:00:00Z");
        let step = StepReport {
            name: "Test".to_owned(),
            state: PipelineStepState::Failed,
            started_at: now,
            finished_at: now,
            duration: Some(Duration::from_millis(1_500)),
            output: Some("no\n".to_owned()),
            notices: vec!["slow".to_owned()],
            is_unsupported: false,
        };
        let job = JobReport {
            id: "unit".to_owned(),
            name: "Unit tests".to_owned(),
            state: PipelineStepState::Failed,
            started_at: now,
            finished_at: now,
            duration: Some(Duration::from_secs(2)),
            steps: vec![step],
            notices: Vec::new(),
            is_unsupported: false,
        };
        let report = WorkflowReport {
            path: "/a b/ci.yml".into(),
            name: "CI".to_owned(),
            folder: "/a b".into(),
            started_at: now.unwrap(),
            finished_at: now.unwrap(),
            jobs: vec![job],
            notices: Vec::new(),
        };
        let date = "2026-06-10T12:00:00Z";
        let step = json!({
            "name": "Test", "state": "failed", "startedAt": date, "finishedAt": date, "duration": 1.5, "output": "no\n",
            "notices": ["slow"], "skippedAsUnsupported": false
        });
        let job = json!({
            "id": "unit", "name": "Unit tests", "state": "failed", "startedAt": date, "finishedAt": date, "duration": 2.0,
            "steps": [step], "notices": [], "skippedAsUnsupported": false
        });
        let expected = json!({
            "workflowPath": "file:///a%20b/ci.yml", "workflowName": "CI", "workingDirectory": "/a b", "startedAt": date,
            "finishedAt": date, "jobs": [job], "notices": [], "outcome": "failed", "unsupportedSkips": []
        });
        assert_eq!(serde_json::to_value(ReportDocument::new(&report)).unwrap(), expected);
    }

    #[test]
    fn a_drive_is_no_host() {
        assert_eq!(file_url("C:/é.yml"), "file:///C:/%C3%A9.yml");
    }
}
