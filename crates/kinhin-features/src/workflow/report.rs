//! How a test went. `LocalRunReport.swift`.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_domain::{PipelineStepState, Timestamp};

/// A finished test.
#[derive(Clone, Debug, PartialEq)]
pub struct WorkflowReport {
    /// The file.
    pub path: PathBuf,
    /// The workflow's name.
    pub name: String,
    /// The folder that each job got a copy of.
    pub folder: PathBuf,
    /// When it started.
    pub started_at: Timestamp,
    /// When it ended.
    pub finished_at: Timestamp,
    /// The jobs that ran or were skipped, in that order.
    pub jobs: Vec<JobReport>,
    /// What to know about the whole of it.
    pub notices: Vec<String>,
}

/// A job of a finished test.
#[derive(Clone, Debug, PartialEq)]
pub struct JobReport {
    /// Its key in the file.
    pub id: String,
    /// Its name.
    pub name: String,
    /// How it ended.
    pub state: PipelineStepState,
    /// When it started, unless it was skipped.
    pub started_at: Option<Timestamp>,
    /// When it ended, unless it was skipped.
    pub finished_at: Option<Timestamp>,
    /// How long it took, unless it was skipped.
    pub duration: Option<Duration>,
    /// Its steps.
    pub steps: Vec<StepReport>,
    /// What to know about it.
    pub notices: Vec<String>,
    /// It was skipped because kinhin cannot run it.
    pub is_unsupported: bool,
}

/// A step of a finished job.
#[derive(Clone, Debug, PartialEq)]
pub struct StepReport {
    /// Its name.
    pub name: String,
    /// How it ended.
    pub state: PipelineStepState,
    /// When it started, if it ran.
    pub started_at: Option<Timestamp>,
    /// When it ended, if it ran.
    pub finished_at: Option<Timestamp>,
    /// How long it took, if it ran.
    pub duration: Option<Duration>,
    /// The end of what it printed, if it printed something.
    pub output: Option<String>,
    /// What to know about it.
    pub notices: Vec<String>,
    /// It was skipped because kinhin cannot run it, and not on purpose.
    pub is_unsupported: bool,
}

/// What a test proves.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    /// Everything ran and passed.
    Succeeded,
    /// What ran passed, but something was left out that a forge would run, so this proves less than a pass.
    Partial,
    /// A job failed.
    Failed,
    /// A job did not run.
    Skipped,
}

impl Outcome {
    /// Its name in JSON.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Succeeded => "succeeded",
            Self::Partial => "partial",
            Self::Failed => "failed",
            Self::Skipped => "skipped",
        }
    }
}

impl JobReport {
    /// A job that did not run.
    pub(super) fn skipped(id: &str, name: &str, why: String, is_unsupported: bool) -> Self {
        Self {
            id: id.to_owned(),
            name: name.to_owned(),
            state: PipelineStepState::Skipped,
            started_at: None,
            finished_at: None,
            duration: None,
            steps: Vec::new(),
            notices: vec![why],
            is_unsupported,
        }
    }

    /// It and its steps that were skipped because kinhin cannot run them, each with the reason.
    fn unsupported(&self) -> impl Iterator<Item = String> {
        let why = |notices: &[String]| notices.first().cloned().unwrap_or_default();
        let own = self
            .is_unsupported
            .then(|| format!("{}: {}", self.id, why(&self.notices)));
        let steps = self.steps.iter().filter(|step| step.is_unsupported);
        let steps = steps.map(move |step| format!("{} / {}: {}", self.id, step.name, why(&step.notices)));
        own.into_iter().chain(steps)
    }
}

impl StepReport {
    /// A step that did not run.
    pub(super) fn skipped(name: &str, why: String, is_unsupported: bool) -> Self {
        Self {
            name: name.to_owned(),
            state: PipelineStepState::Skipped,
            started_at: None,
            finished_at: None,
            duration: None,
            output: None,
            notices: vec![why],
            is_unsupported,
        }
    }
}

/// Everything in `jobs` that was skipped because kinhin cannot run it, as "job" or "job / step" with the reason.
pub(super) fn unsupported(jobs: &[JobReport]) -> Vec<String> {
    jobs.iter().flat_map(JobReport::unsupported).collect()
}

impl WorkflowReport {
    /// Every job and step that was skipped because kinhin cannot run it, as "job" or "job / step" with the reason.
    #[must_use]
    pub fn unsupported(&self) -> Vec<String> {
        unsupported(&self.jobs)
    }

    /// How many jobs failed.
    #[must_use]
    pub fn failed_jobs(&self) -> usize {
        let failed = self.jobs.iter().filter(|job| job.state == PipelineStepState::Failed);
        failed.count()
    }

    /// What the test proves.
    #[must_use]
    pub fn outcome(&self) -> Outcome {
        if self.failed_jobs() > 0 {
            Outcome::Failed
        } else if !self.unsupported().is_empty() {
            Outcome::Partial
        } else if self.jobs.iter().all(|job| job.state == PipelineStepState::Succeeded) {
            Outcome::Succeeded
        } else {
            Outcome::Skipped
        }
    }

    /// How it went, in a line. `WorkflowTestCommand.summaryLine`
    #[must_use]
    pub fn summary(&self) -> String {
        let (outcome, jobs) = (self.outcome().as_str(), self.jobs.len());
        let left_out = match self.unsupported().len() {
            0 => String::new(),
            count => format!(" · {count} skipped as unsupported"),
        };
        format!("summary: {outcome} · {jobs} job(s){left_out}")
    }

    /// Whether it is good enough: with `is_lenient` also when something was left out that kinhin cannot run.
    #[must_use]
    pub fn is_pass(&self, is_lenient: bool) -> bool {
        match self.outcome() {
            Outcome::Succeeded => true,
            Outcome::Partial => is_lenient,
            Outcome::Failed | Outcome::Skipped => false,
        }
    }

    /// How a run that is no pass ended, in a sentence.
    #[must_use]
    pub fn shortfall(&self) -> Option<String> {
        let (failed, unsupported) = (self.failed_jobs(), self.unsupported().len());
        match self.outcome() {
            Outcome::Succeeded => None,
            Outcome::Partial => Some(format!(
                "{unsupported} job(s) or step(s) were skipped as unsupported, so this proves less than a pass"
            )),
            Outcome::Failed => Some(format!("{failed} job(s) failed")),
            Outcome::Skipped => Some("not every job ran".to_owned()),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn job(state: PipelineStepState, steps: Vec<StepReport>) -> JobReport {
        JobReport {
            state,
            steps,
            notices: Vec::new(),
            ..JobReport::skipped("a", "A", String::new(), false)
        }
    }

    fn report(jobs: Vec<JobReport>) -> WorkflowReport {
        let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
        WorkflowReport {
            path: PathBuf::from("/repo/ci.yml"),
            name: "ci".to_owned(),
            folder: PathBuf::from("/repo"),
            started_at: now,
            finished_at: now,
            jobs,
            notices: Vec::new(),
        }
    }

    /// The outcomes of `LocalWorkflowRunnerTests`
    #[test]
    fn a_partial_result_is_no_pass() {
        use PipelineStepState::{Failed, Skipped, Succeeded};

        let unsupported = |name: &str| StepReport::skipped(name, format!("no {name}"), true);
        let on_purpose = StepReport::skipped("b", "if: false".to_owned(), false);
        for (jobs, outcome, passes, shortfall) in [
            (vec![job(Succeeded, vec![on_purpose])], "succeeded", [true, true], None),
            (
                vec![job(Succeeded, vec![unsupported("x"), unsupported("y")])],
                "partial",
                [false, true],
                Some("2 job(s) or step(s) were skipped as unsupported, so this proves less than a pass"),
            ),
            (
                vec![job(Failed, vec![unsupported("x")]), job(Succeeded, Vec::new())],
                "failed",
                [false, false],
                Some("1 job(s) failed"),
            ),
            (
                vec![job(Succeeded, Vec::new()), job(Skipped, Vec::new())],
                "skipped",
                [false, false],
                Some("not every job ran"),
            ),
        ] {
            let report = report(jobs);
            assert_eq!(report.outcome().as_str(), outcome);
            assert_eq!([report.is_pass(false), report.is_pass(true)], passes);
            assert_eq!(report.shortfall().as_deref(), shortfall);
        }
    }

    #[test]
    fn what_was_left_out_is_named_with_the_reason() {
        let matrix = JobReport::skipped("m", "M", "matrix job skipped".to_owned(), true);
        let step = StepReport::skipped("deploy", "uses: x skipped".to_owned(), true);
        let report = report(vec![matrix, job(PipelineStepState::Succeeded, vec![step])]);
        assert_eq!(
            report.unsupported(),
            ["m: matrix job skipped", "a / deploy: uses: x skipped"]
        );
        assert_eq!(
            report.summary(),
            "summary: partial · 2 job(s) · 2 skipped as unsupported"
        );
        let passed = self::report(vec![job(PipelineStepState::Succeeded, Vec::new())]);
        assert_eq!(passed.summary(), "summary: succeeded · 1 job(s)");
    }
}
