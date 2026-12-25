//! Runs the jobs of a workflow, one after the other. The second half of `LocalWorkflowRunner.swift`.

use std::collections::BTreeMap;
use std::fmt;
use std::pin::pin;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::redact::ChunkedOutput;
use kinhin_domain::{PipelineStepState, Redactor, Timestamp};
use tokio::sync::mpsc::unbounded_channel;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::container::{Room, Script, Trouble};
use super::error::WorkflowProblem;
use super::expression::{Surroundings, Verdict, add, judge};
use super::report::{JobReport, StepReport, WorkflowReport, unsupported};
use super::script::{FILES, WORKSPACE, folder, preamble};
use super::source::{WorkflowSource, check_size};
use super::{WorkflowDocument, WorkflowError, WorkflowJob, WorkflowStep};
use crate::tasks::{Attempt, DockerExecution, DockerExecutor, Note, StartError, random_id, unlisted};

/// How much of the end of what a step printed is in the report, in characters.
pub(super) const LONGEST_OUTPUT: usize = 200_000;
/// How long a step may take, in minutes: usually, and at most.
const USUAL_MINUTES: i64 = 30;
const MOST_MINUTES: i64 = 360;
/// How long a job waits for room among the other containers, in seconds.
const LONGEST_WAIT: i64 = 30 * 60;
/// What the log and `kinhin` call a job of a workflow. It is no task of the config.
const NAME: &str = "workflow";
/// What every report says first.
const ISOLATION: &str = "each job runs in a closed Docker container with a copy of the folder; what its steps write stays \
                         there and goes with it";

/// What happens while a test runs.
#[derive(Clone, Copy, Debug)]
pub enum WorkflowEvent<'a> {
    /// A job starts.
    JobStarted(&'a WorkflowJob),
    /// A job ended or was skipped.
    JobFinished(&'a JobReport),
    /// A step starts.
    StepStarted(&'a str),
    /// A piece of what it prints.
    StepOutput(&'a str),
    /// A step ended.
    StepFinished(&'a str, PipelineStepState),
    /// Something to know about what just happened.
    Notice(&'a str),
}

impl fmt::Display for WorkflowEvent<'_> {
    /// What a person reads of it, without a line break. `WorkflowTestCommand.swift`.
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::JobStarted(job) => write!(formatter, "▸ job '{}'", job.id),
            Self::JobFinished(job) => write!(formatter, "  job '{}': {}", job.id, job.state.as_str()),
            Self::StepStarted(name) => write!(formatter, "  ▸ {name}"),
            Self::StepOutput(text) => formatter.write_str(text),
            Self::StepFinished(name, state) => write!(formatter, "    {} {name}", symbol(*state)),
            Self::Notice(text) => write!(formatter, "  note: {text}"),
        }
    }
}

/// `PipelineFormatter.symbol`
const fn symbol(state: PipelineStepState) -> &'static str {
    match state {
        PipelineStepState::Pending => "○",
        PipelineStepState::Running => "◐",
        PipelineStepState::Succeeded => "✓",
        PipelineStepState::Failed => "✕",
        PipelineStepState::Skipped => "–",
        PipelineStepState::Cancelled => "⊘",
    }
}

/// Takes the events.
pub type OnWorkflowEvent<'a> = dyn FnMut(WorkflowEvent<'_>) + Send + 'a;

/// Runs workflows in Docker.
#[derive(Clone)]
pub struct WorkflowTester {
    /// Makes the containers. Its source says how closed they have to be.
    pub docker: DockerExecutor,
}

impl WorkflowTester {
    /// Runs the jobs of `source`, or only the one that was `asked` for, and says how that went. When `cancel` is cancelled it
    /// ends what runs. No container of it is left in any case.
    ///
    /// # Errors
    ///
    /// When the workflow cannot run, there is no container for it, or it was cancelled.
    pub async fn run(
        &self,
        source: &WorkflowSource,
        asked: Option<&str>,
        cancel: &CancellationToken,
        on_event: &mut OnWorkflowEvent<'_>,
    ) -> Result<WorkflowReport, WorkflowProblem> {
        let WorkflowSource { document, folder } = source;
        let planned = document.plan(asked)?;
        self.require_small(source).await?;
        let started_at = self.now();
        let mut notices = vec![ISOLATION.to_owned()];
        if let Some(job) = planned.first().filter(|job| asked.is_some() && !job.needs.is_empty()) {
            notices.push(format!("--job {} selected; its needs were not run", job.id));
        }
        for notice in &notices {
            on_event(WorkflowEvent::Notice(notice));
        }
        let mut jobs: Vec<JobReport> = Vec::new();
        for job in planned {
            let report = match reason_to_skip(job, &jobs) {
                Some((why, is_unsupported)) => {
                    on_event(WorkflowEvent::Notice(&format!("{}: {why}", job.id)));
                    JobReport::skipped(&job.id, &job.name, why, is_unsupported)
                }
                None => self.job(document, job, source, cancel, on_event).await?,
            };
            on_event(WorkflowEvent::JobFinished(&report));
            jobs.push(report);
        }
        let left_out = unsupported(&jobs).len();
        if left_out > 0 {
            let text = format!("{left_out} job/step(s) skipped as unsupported: the result is partial, not a pass");
            notices.push(text);
        }
        Ok(WorkflowReport {
            path: document.path.clone(),
            name: document.name.clone(),
            folder: folder.clone(),
            started_at,
            finished_at: self.now(),
            jobs,
            notices,
        })
    }

    fn now(&self) -> Timestamp {
        self.docker.clock.wall().into()
    }

    async fn require_small(&self, source: &WorkflowSource) -> Result<(), WorkflowError> {
        let (os, folder) = (Arc::clone(&self.docker.os), source.folder.clone());
        let looking = spawn_blocking(move || check_size(&*os, &folder));
        // It fails only when the process ends.
        looking.await.unwrap_or(Ok(()))
    }

    /// Runs `job` in a container of its own.
    async fn job(
        &self,
        document: &WorkflowDocument,
        job: &WorkflowJob,
        source: &WorkflowSource,
        cancel: &CancellationToken,
        on_event: &mut OnWorkflowEvent<'_>,
    ) -> Result<JobReport, WorkflowProblem> {
        on_event(WorkflowEvent::JobStarted(job));
        let (started_at, start) = (self.now(), self.docker.clock.elapsed());
        let no_container = |trouble| match trouble {
            Trouble::Cancelled => WorkflowProblem::Cancelled,
            Trouble::Failed(why) => WorkflowProblem::NoContainer {
                job: job.id.clone(),
                why,
            },
        };
        let execution = self.open(cancel, on_event).await.map_err(no_container)?;
        let ended = match Room::furnish(&execution, &source.folder, cancel).await {
            Ok(room) => {
                let mut run = JobRun::new(self, document, job, &room);
                // Cancelled is all that can go wrong with the whole of it.
                let ended = run.steps(cancel, on_event).await;
                ended
                    .map(|()| (run.state(), run.reports, run.notices))
                    .map_err(|Cancelled| WorkflowProblem::Cancelled)
            }
            Err(trouble) => Err(no_container(trouble)),
        };
        // Also when it was cancelled.
        execution.close().await;
        let (state, steps, notices) = ended?;
        Ok(JobReport {
            id: job.id.clone(),
            name: job.name.clone(),
            state,
            started_at: Some(started_at),
            finished_at: Some(self.now()),
            duration: Some(self.docker.clock.elapsed().saturating_sub(start)),
            steps,
            notices,
            is_unsupported: false,
        })
    }

    /// Starts a container, and tells what that waits for.
    async fn open(
        &self,
        cancel: &CancellationToken,
        on_event: &mut OnWorkflowEvent<'_>,
    ) -> Result<DockerExecution, Trouble> {
        let run = random_id(&*self.docker.os, 8).map_err(|error| Trouble::Failed(error.to_string()))?;
        let (notes, mut told) = unbounded_channel();
        let attempt = Attempt {
            task: unlisted(NAME, String::new(), LONGEST_WAIT),
            run,
            number: 1,
            environment: BTreeMap::new(),
            secrets: BTreeMap::new(),
            notes,
        };
        let mut last = String::new();
        let mut tell = |note| {
            // What it waits for is told again and again.
            if let Note::Waits(text) | Note::Says(text) = note
                && text != last
            {
                on_event(WorkflowEvent::Notice(&text));
                last = text;
            }
        };
        let opened = {
            let mut opening = pin!(self.docker.open(attempt, cancel));
            loop {
                tokio::select! {
                    biased;
                    Some(note) = told.recv() => tell(note),
                    opened = &mut opening => break opened,
                }
            }
        };
        // What was told just before the end.
        while let Ok(note) = told.try_recv() {
            tell(note);
        }
        opened.map_err(|error| match error {
            StartError::Cancelled => Trouble::Cancelled,
            error => Trouble::Failed(with_remedy(error.to_string())),
        })
    }
}

/// `why` there is no container, with what helps when that is only the image. Docker looks for one that is not here in the
/// registry of its makers, where nobody has it.
fn with_remedy(why: String) -> String {
    if why.contains("Unable to find image") || why.contains("pull access denied") {
        return why + "\nMake the image with: kinhin image prepare --docker";
    }
    why
}

/// Why `job` does not run after `earlier` ones, and whether that is because kinhin cannot run it.
fn reason_to_skip(job: &WorkflowJob, earlier: &[JobReport]) -> Option<(String, bool)> {
    let is_needed = |report: &&JobReport| job.needs.contains(&report.id);
    let has_not_succeeded = |report: &JobReport| report.state != PipelineStepState::Succeeded;
    if earlier.iter().filter(is_needed).any(has_not_succeeded) {
        return Some(("skipped because a dependency did not succeed".to_owned(), false));
    }
    if earlier.iter().any(|report| report.state == PipelineStepState::Failed) {
        return Some(("skipped because an earlier job failed".to_owned(), false));
    }
    job.gap.map(|gap| (gap.describe(), true))
}

struct Cancelled;

/// A job while its steps run.
struct JobRun<'a> {
    tester: &'a WorkflowTester,
    document: &'a WorkflowDocument,
    job: &'a WorkflowJob,
    room: &'a Room<'a>,
    surroundings: Surroundings,
    /// The variables of every step, but for what the steps hand on.
    env: BTreeMap<String, String>,
    handed_on: BTreeMap<String, String>,
    paths: Vec<String>,
    has_failed: bool,
    reports: Vec<StepReport>,
    notices: Vec<String>,
}

impl<'a> JobRun<'a> {
    fn new(
        tester: &'a WorkflowTester,
        document: &'a WorkflowDocument,
        job: &'a WorkflowJob,
        room: &'a Room<'a>,
    ) -> Self {
        let surroundings = Surroundings {
            workspace: WORKSPACE.to_owned(),
            os: "Linux".to_owned(),
            arch: room.arch.clone(),
        };
        let given = [
            ("CI", "true".to_owned()),
            ("GITHUB_ACTIONS", "true".to_owned()),
            ("GITHUB_WORKSPACE", surroundings.workspace.clone()),
            ("GITHUB_ENV", format!("{FILES}/env")),
            ("GITHUB_PATH", format!("{FILES}/path")),
            ("RUNNER_OS", surroundings.os.clone()),
            ("RUNNER_ARCH", surroundings.arch.clone()),
        ];
        let mut env = given.map(|(name, value)| (name.to_owned(), value)).into();
        let mut notices = Vec::new();
        surroundings.add_variables(&mut env, &document.env, &mut notices);
        surroundings.add_variables(&mut env, &job.env, &mut notices);
        if job.has_condition {
            add(
                &mut notices,
                "the `if:` of a job is not read, so this one runs".to_owned(),
            );
        }
        Self {
            tester,
            document,
            job,
            room,
            surroundings,
            env,
            handed_on: BTreeMap::new(),
            paths: Vec::new(),
            has_failed: false,
            reports: Vec::new(),
            notices,
        }
    }

    const fn state(&self) -> PipelineStepState {
        if self.has_failed && !self.job.continue_on_error {
            PipelineStepState::Failed
        } else if self.reports.is_empty() {
            PipelineStepState::Skipped
        } else {
            PipelineStepState::Succeeded
        }
    }

    async fn steps(&mut self, cancel: &CancellationToken, on_event: &mut OnWorkflowEvent<'_>) -> Result<(), Cancelled> {
        for notice in &self.notices {
            on_event(WorkflowEvent::Notice(notice));
        }
        let job = self.job;
        for step in &job.steps {
            let report = match self.without_running(step) {
                Some(report) => {
                    for notice in &report.notices {
                        on_event(WorkflowEvent::Notice(&format!("{}: {notice}", step.name)));
                    }
                    report
                }
                None => self.step(step, cancel, on_event).await?,
            };
            on_event(WorkflowEvent::StepFinished(&step.name, report.state));
            self.reports.push(report);
        }
        Ok(())
    }

    /// The report of a step that needs no shell.
    fn without_running(&self, step: &WorkflowStep) -> Option<StepReport> {
        let skipped = |why, is_unsupported| Some(StepReport::skipped(&step.name, why, is_unsupported));
        match judge(step.condition.as_deref(), self.has_failed) {
            Verdict::Runs => {}
            Verdict::Skipped(why) => return skipped(why, false),
            Verdict::Unsupported(why) => return skipped(why, true),
        }
        match (&step.run, &step.uses) {
            (Some(_), _) => None,
            (None, Some(uses)) if uses.split('@').next() == Some("actions/checkout") => {
                let why = format!("uses: {uses} treated as a no-op (the folder is already there)");
                let report = StepReport::skipped(&step.name, why, false);
                let state = PipelineStepState::Succeeded;
                Some(StepReport { state, ..report })
            }
            (None, Some(uses)) => {
                let why = format!("uses: {uses} skipped (third-party actions are not supported)");
                skipped(why, true)
            }
            (None, None) => skipped("step has neither run nor uses".to_owned(), false),
        }
    }

    async fn step(
        &mut self,
        step: &WorkflowStep,
        cancel: &CancellationToken,
        on_event: &mut OnWorkflowEvent<'_>,
    ) -> Result<StepReport, Cancelled> {
        let mut notices = Vec::new();
        let (text, folder) = self.script(step, &mut notices);
        for notice in &notices {
            on_event(WorkflowEvent::Notice(&format!("{}: {notice}", step.name)));
        }
        let told = notices.len();
        on_event(WorkflowEvent::StepStarted(&step.name));
        let minutes = step
            .timeout_minutes
            .or(self.job.timeout_minutes)
            .unwrap_or(USUAL_MINUTES);
        let minutes = minutes.clamp(1, MOST_MINUTES);
        let script = Script {
            text,
            folder: &folder,
            shell: self.document.shell(self.job, step.shell.as_deref()),
            timeout: Duration::from_mins(minutes.unsigned_abs()),
        };
        let (timeout, clock) = (script.timeout, &self.tester.docker.clock);
        let (started_at, start) = (self.tester.now(), clock.elapsed());
        let mut masked = ChunkedOutput::new(Arc::clone(&self.tester.docker.redactor));
        let mut show = |text: String| {
            if !text.is_empty() {
                on_event(WorkflowEvent::StepOutput(&text));
            }
        };
        let mut on_text = |text: &str| show(masked.append(text));
        let result = self.room.run(script, cancel, &mut on_text).await;
        show(masked.finish());
        let duration = clock.elapsed().saturating_sub(start);
        let result = result.map_err(Trouble::from);
        let (has_succeeded, output) = match result {
            Err(Trouble::Cancelled) => return Err(Cancelled),
            Err(Trouble::Failed(why)) => {
                notices.push(format!("shell failed: {why}"));
                (false, String::new())
            }
            Ok(result) => {
                if !result.succeeded() && duration >= timeout {
                    notices.push(format!("the step took longer than {minutes} minute(s) and was ended"));
                    self.room
                        .end_all(cancel)
                        .await
                        .or_else(|trouble| trouble.note(&mut notices))?;
                }
                (result.succeeded(), self.end_of(&result.stdout))
            }
        };
        match self.room.handed_on(cancel).await {
            Ok(found) => {
                if found.has_more {
                    notices.push("multiline GITHUB_ENV entries are not supported".to_owned());
                }
                (self.handed_on, self.paths) = (found.variables, found.paths);
            }
            Err(trouble) => trouble.note(&mut notices)?,
        }
        for notice in notices.iter().skip(told) {
            on_event(WorkflowEvent::Notice(&format!("{}: {notice}", step.name)));
        }
        self.has_failed |= !has_succeeded && !step.continue_on_error;
        let state = if has_succeeded {
            PipelineStepState::Succeeded
        } else {
            PipelineStepState::Failed
        };
        Ok(StepReport {
            name: step.name.clone(),
            state,
            started_at: Some(started_at),
            finished_at: Some(self.tester.now()),
            duration: Some(duration),
            output: Some(output).filter(|output| !output.is_empty()),
            notices,
            is_unsupported: false,
        })
    }

    /// What the shell of `step` reads, and the folder that it starts in.
    fn script(&self, step: &WorkflowStep, notices: &mut Vec<String>) -> (String, String) {
        let mut env = self.env.clone();
        env.extend(self.handed_on.clone());
        let job = env.clone();
        self.surroundings.add_variables(&mut env, &step.env, notices);
        let own = env.iter().filter(|(name, _)| step.env.contains_key(*name));
        let own = own.map(|(name, value)| (name.clone(), value.clone())).collect();
        let run = step.run.as_deref().unwrap_or_default();
        let run = self.surroundings.expand(run, &env, notices);
        let usual = self.job.defaults.working_directory.as_ref();
        let usual = usual.or(self.document.defaults.working_directory.as_ref());
        let start = step.working_directory.as_ref().or(usual);
        let start = start.map(|start| self.surroundings.expand(start, &env, notices));
        let script = preamble(&job, &self.paths, &own) + &run + "\n";
        (script, folder(start.as_deref()))
    }

    /// The end of `output`, masked.
    fn end_of(&self, output: &str) -> String {
        let output = self.tester.docker.redactor.redact(output);
        let skipped = output.chars().count().saturating_sub(LONGEST_OUTPUT);
        output.chars().skip(skipped).collect()
    }
}

impl Trouble {
    /// Adds what failed to `notices`. A step does not fail for it.
    fn note(self, notices: &mut Vec<String>) -> Result<(), Cancelled> {
        match self {
            Self::Cancelled => Err(Cancelled),
            Self::Failed(why) => {
                notices.push(why);
                Ok(())
            }
        }
    }
}

#[cfg(test)]
mod tests;
