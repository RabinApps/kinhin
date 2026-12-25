//! The test of a workflow file, with what is known of its jobs while it goes on.

use std::path::PathBuf;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{PipelineStepState, Redactor};
use kinhin_features::workflow::{
    JobReport, WorkflowEvent, WorkflowProblem, WorkflowReport, WorkflowSource, WorkflowTester,
};
use kinhin_schema::rpc::{PipelineStepState as Told, WorkflowTestJob, WorkflowTestOutcome, WorkflowTestStatus};
use tokio_util::sync::CancellationToken;

use super::output::OutputWriter;
use super::{Halt, JobOutput};
use crate::{Refusal, Workshop};

/// How many notices are told. The lines have all of them.
const MOST_NOTICES: usize = 200;

/// A workflow that can run, as far as one can tell without a container.
pub(super) struct WorkflowTest {
    tester: WorkflowTester,
    source: WorkflowSource,
    /// The path as the client named it, so that it knows its own file again.
    path: String,
    job: Option<String>,
}

impl WorkflowTest {
    /// Reads the file at `path`.
    ///
    /// # Errors
    ///
    /// When it or its folder belongs to somebody else, when it is no workflow, or has no such `job`.
    pub(super) async fn plan(workshop: &Workshop, path: String, job: Option<String>) -> Result<Self, Refusal> {
        let file = PathBuf::from(&path);
        let read = workshop.away(move |workshop| {
            let source = workshop.read_workflow(&file, true)?;
            Ok((source, workshop.workflow_tester()))
        });
        let (source, tester) = read.await.flatten()?;
        source.document.plan(job.as_deref())?;
        Ok(Self {
            tester,
            source,
            path,
            job,
        })
    }

    /// Runs it. A test that is no pass is a job that failed.
    pub(super) async fn carry_out(&self, output: &JobOutput, cancel: &CancellationToken) -> Result<(), Halt> {
        let mut progress = Progress::new(self, output, &self.tester.docker.redactor);
        let mut on_event = |event: WorkflowEvent<'_>| progress.take(&event);
        let asked = self.job.as_deref();
        let ended = self.tester.run(&self.source, asked, cancel, &mut on_event).await;
        progress.end(ended)
    }
}

/// Shows the events of a test to whoever asks for the job.
struct Progress<'a> {
    output: &'a JobOutput,
    redactor: &'a LogRedactor,
    status: WorkflowTestStatus,
    /// Takes the output of the step that runs.
    step: Option<OutputWriter<'a>>,
}

impl<'a> Progress<'a> {
    fn new(test: &WorkflowTest, output: &'a JobOutput, redactor: &'a LogRedactor) -> Self {
        // It was planned before, so there is a plan.
        let planned = test.source.document.plan(test.job.as_deref()).unwrap_or_default();
        let jobs = planned.into_iter().map(|job| WorkflowTestJob {
            id: redactor.redact(&job.id),
            name: redactor.redact(&job.name),
            state: Told::Pending,
            duration_seconds: None,
        });
        let progress = Self {
            output,
            redactor,
            status: WorkflowTestStatus {
                path: test.path.clone(),
                outcome: None,
                jobs: jobs.collect(),
                notices: Vec::new(),
                unsupported_skips: Vec::new(),
            },
            step: None,
        };
        progress.tell();
        progress
    }

    fn tell(&self) {
        self.output.show_workflow(self.status.clone());
    }

    fn take(&mut self, event: &WorkflowEvent<'_>) {
        if let WorkflowEvent::StepOutput(text) = event {
            let output = self.output;
            self.step.get_or_insert_with(|| OutputWriter::new(output)).append(text);
            return;
        }
        // The step has ended, or what it says next comes after this line.
        self.end_step();
        self.output.say(&event.to_string());
        match event {
            WorkflowEvent::JobStarted(job) => self.put(&job.id, &Told::Running, None),
            WorkflowEvent::JobFinished(job) => self.put(&job.id, &state(job), seconds(job)),
            WorkflowEvent::Notice(text) => self.note(text),
            WorkflowEvent::StepStarted(_) | WorkflowEvent::StepFinished(..) | WorkflowEvent::StepOutput(_) => return,
        }
        self.tell();
    }

    fn end_step(&mut self) {
        if let Some(step) = self.step.take() {
            step.finish();
        }
    }

    fn put(&mut self, id: &str, state: &Told, duration_seconds: Option<i64>) {
        let id = self.redactor.redact(id);
        for job in self.status.jobs.iter_mut().filter(|job| job.id == id) {
            job.state = state.clone();
            job.duration_seconds = duration_seconds;
        }
    }

    fn note(&mut self, text: &str) {
        let text = self.redactor.redact(text);
        if self.status.notices.len() < MOST_NOTICES && !self.status.notices.contains(&text) {
            self.status.notices.push(text);
        }
    }

    fn end(mut self, ended: Result<WorkflowReport, WorkflowProblem>) -> Result<(), Halt> {
        self.end_step();
        let result = match ended {
            Ok(report) => self.report(&report),
            Err(problem) => Err(self.give_up(&problem)),
        };
        self.tell();
        result
    }

    fn report(&mut self, report: &WorkflowReport) -> Result<(), Halt> {
        report.notices.iter().for_each(|notice| self.note(notice));
        let unsupported = report.unsupported();
        self.status.unsupported_skips = unsupported.iter().map(|skip| self.redactor.redact(skip)).collect();
        for skip in &self.status.unsupported_skips {
            self.output.say(&format!("  unsupported: {skip}"));
        }
        self.output.say(&report.summary());
        self.status.outcome = Some(WorkflowTestOutcome::from(report.outcome().as_str().to_owned()));
        let shortfall = report.shortfall();
        shortfall.map_or(Ok(()), |problem| Err(Halt::Failed { problem, command: None }))
    }

    /// No job goes on, and none starts any more.
    fn give_up(&mut self, problem: &WorkflowProblem) -> Halt {
        let is_cancelled = *problem == WorkflowProblem::Cancelled;
        for job in &mut self.status.jobs {
            job.state = match job.state {
                Told::Pending | Told::Running if is_cancelled => Told::Cancelled,
                Told::Running => Told::Failed,
                Told::Pending => Told::Skipped,
                _ => continue,
            };
        }
        if is_cancelled {
            return Halt::Cancelled;
        }
        let problem = problem.to_string();
        Halt::Failed { problem, command: None }
    }
}

fn state(job: &JobReport) -> Told {
    Told::from(job.state.as_str().to_owned())
}

fn seconds(job: &JobReport) -> Option<i64> {
    let duration = job.duration.filter(|_| job.state != PipelineStepState::Skipped);
    duration.and_then(|duration| i64::try_from(duration.as_secs()).ok())
}
