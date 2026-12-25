//! `workflow_read`: what a workflow file has, before `job_start` runs it.

use std::path::Path;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Redactor;
use kinhin_features::workflow::{WorkflowJob, WorkflowSource};
use kinhin_schema::rpc::{WorkflowReadJob, WorkflowReadReply};

use super::Service;
use crate::{Answer, Refusal};

impl Service {
    /// Reads the workflow file at `path`. Nothing of it is run.
    pub(super) async fn read_workflow(&self, path: String) -> Result<Answer, Refusal> {
        let read = self.workshop.away(move |workshop| {
            let source = workshop.read_workflow(Path::new(&path), true);
            Ok(told(path, &source?, &workshop.redactor))
        });
        read.await.flatten().and_then(|reply| Answer::with(&reply))
    }
}

fn told(path: String, source: &WorkflowSource, redactor: &LogRedactor) -> WorkflowReadReply {
    let job = |job: &WorkflowJob| WorkflowReadJob {
        id: redactor.redact(&job.id),
        name: redactor.redact(&job.name),
        steps: i64::try_from(job.steps.len()).unwrap_or(i64::MAX),
        runs_on: redactor.redact(&job.runs_on.to_string()),
        unsupported: job.gap.as_ref().map(|gap| gap.describe()),
    };
    WorkflowReadReply {
        path,
        name: redactor.redact(&source.document.name),
        folder: source.folder.display().to_string(),
        jobs: source.document.jobs.iter().map(job).collect(),
    }
}
