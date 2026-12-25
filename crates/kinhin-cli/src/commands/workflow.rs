//! `workflow test`, and `workflow route`. `WorkflowTestCommand.swift`.

mod document;
mod route;

use kinhin_daemon::Workshop;
use kinhin_features::workflow::{
    JobGap, Outcome, WorkflowDocument, WorkflowEvent, WorkflowProblem, WorkflowReport, WorkflowSource, locate,
};
use tokio_util::sync::CancellationToken;

use super::foreground::{until_ended, with_log};
use crate::arguments::{TestWorkflow, WorkflowCommand};
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;
use document::ReportDocument;

pub(super) async fn run(machine: Machine, command: WorkflowCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        WorkflowCommand::Test(asked) => run_test(machine, asked, output).await,
        WorkflowCommand::Route(asked) => Box::pin(route::run(machine, asked, output)).await,
    }
}

async fn run_test(machine: Machine, asked: TestWorkflow, output: &mut Output) -> Result<u8, Failure> {
    // Before anything is started, so that a request to end is never missed.
    let ended = machine.listen_in_terminal()?;
    let folder = machine.working_directory.clone();
    let (workshop, writer) = machine.workshop()?;
    let path = match &asked.file {
        Some(file) => folder.join(file),
        None => locate(&*workshop.os, &folder)?,
    };
    let source = workshop.read_workflow(&path, false)?;
    if asked.list {
        list(&source.document, output);
        return Ok(0);
    }
    let cancel = CancellationToken::new();
    let testing = test(&workshop, &source, &asked, &cancel, output);
    let report = with_log(&workshop, writer, until_ended(testing, ended, &cancel)).await;
    let report = report.map_err(failure)?;
    if asked.json {
        output.print_json(&ReportDocument::new(&report));
    } else {
        conclude(&report, asked.lenient, output);
    }
    Ok(if report.is_pass(asked.lenient) {
        0
    } else {
        NEEDS_ATTENTION
    })
}

async fn test(
    workshop: &Workshop,
    source: &WorkflowSource,
    asked: &TestWorkflow,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<WorkflowReport, WorkflowProblem> {
    let mut screen = Screen {
        output,
        is_mid_line: false,
    };
    let mut on_event = |event: WorkflowEvent<'_>| {
        if !asked.json {
            screen.show(&event);
        }
    };
    let tester = workshop.workflow_tester();
    let job = asked.job.as_deref();
    Box::pin(tester.run(source, job, cancel, &mut on_event)).await
}

fn failure(problem: WorkflowProblem) -> Failure {
    match problem {
        WorkflowProblem::Invalid(error) => error.into(),
        WorkflowProblem::Cancelled => Failure::new("cancelled", CANCELLED),
        problem @ WorkflowProblem::NoContainer { .. } => Failure::new(problem.to_string(), RUNTIME),
    }
}

/// Shows what happens as it happens.
struct Screen<'a> {
    output: &'a mut Output,
    /// What a step printed last has no line break at its end.
    is_mid_line: bool,
}

impl Screen<'_> {
    fn show(&mut self, event: &WorkflowEvent<'_>) {
        if let WorkflowEvent::StepOutput(text) = event {
            self.output.print_task_text(text);
            self.is_mid_line = !text.ends_with('\n');
            return;
        }
        self.output.end_task_text();
        if self.is_mid_line {
            self.output.print("");
            self.is_mid_line = false;
        }
        let line = event.to_string();
        match event {
            WorkflowEvent::Notice(_) => self.output.note(&line),
            _ => self.output.print(&line),
        }
    }
}

fn list(document: &WorkflowDocument, output: &mut Output) {
    output.print("jobs:");
    for job in &document.jobs {
        let matrix = if job.gap == Some(JobGap::Matrix) {
            " · matrix"
        } else {
            ""
        };
        let (id, name, steps, place) = (&job.id, &job.name, job.steps.len(), &job.runs_on);
        output.print(&format!("  {id} — {name} · {steps} step(s){matrix} · runs-on: {place}"));
    }
}

fn conclude(report: &WorkflowReport, is_lenient: bool, output: &mut Output) {
    output.print(&report.summary());
    for skip in report.unsupported() {
        output.note(&format!("  unsupported: {skip}"));
    }
    if report.outcome() == Outcome::Partial {
        output.note(if is_lenient {
            "  partial result accepted (--lenient)"
        } else {
            "  partial result is not a pass: exit 1 (pass --lenient to accept skipped work)"
        });
    }
}

#[cfg(test)]
mod tests {
    use std::io;
    use std::sync::{Arc, Mutex};

    use kinhin_domain::{PipelineStepState, Timestamp};
    use kinhin_features::workflow::WorkflowError;

    use super::*;
    use crate::failure::CONFIG;

    #[derive(Clone, Default)]
    struct Buffer(Arc<Mutex<Vec<u8>>>);

    impl io::Write for Buffer {
        fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
            self.0.lock().unwrap().write(bytes)
        }

        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }

    impl Buffer {
        fn text(&self) -> String {
            String::from_utf8(self.0.lock().unwrap().clone()).unwrap()
        }
    }

    #[test]
    fn a_step_that_ends_in_the_middle_of_a_line_leaves_the_next_one_whole() {
        let (stdout, stderr) = (Buffer::default(), Buffer::default());
        let mut output = Output::new(Box::new(stdout.clone()), Box::new(stderr.clone()), false);
        let mut screen = Screen {
            output: &mut output,
            is_mid_line: false,
        };
        let ended = WorkflowEvent::StepFinished("Test", PipelineStepState::Succeeded);
        for event in [
            WorkflowEvent::StepStarted("Test"),
            WorkflowEvent::StepOutput("one\ntw"),
            WorkflowEvent::StepOutput("o"),
            ended,
            WorkflowEvent::StepOutput("three\n"),
            WorkflowEvent::Notice("slow"),
            ended,
        ] {
            screen.show(&event);
        }
        assert_eq!(stdout.text(), "  ▸ Test\none\ntwo\n    ✓ Test\nthree\n    ✓ Test\n");
        assert_eq!(stderr.text(), "  note: slow\n");
    }

    #[test]
    fn a_full_result_is_only_summed_up() {
        let (stdout, stderr) = (Buffer::default(), Buffer::default());
        let mut output = Output::new(Box::new(stdout.clone()), Box::new(stderr.clone()), false);
        let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
        let report = WorkflowReport {
            path: "/repo/ci.yml".into(),
            name: "CI".to_owned(),
            folder: "/repo".into(),
            started_at: now,
            finished_at: now,
            jobs: Vec::new(),
            notices: Vec::new(),
        };
        conclude(&report, false, &mut output);
        assert_eq!(
            (stdout.text().as_str(), stderr.text().as_str()),
            ("summary: succeeded · 0 job(s)\n", "")
        );
    }

    #[test]
    fn each_problem_has_its_exit_code() {
        let refused = WorkflowProblem::Invalid(WorkflowError::NoJobs("ci.yml".to_owned()));
        assert_eq!(failure(refused), Failure::new("ci.yml defines no jobs", CONFIG));
        assert_eq!(
            failure(WorkflowProblem::Cancelled),
            Failure::new("cancelled", CANCELLED)
        );
        let (job, why) = ("a".to_owned(), "no Docker".to_owned());
        let text = "no container for the job 'a': no Docker";
        assert_eq!(
            failure(WorkflowProblem::NoContainer { job, why }),
            Failure::new(text, RUNTIME)
        );
    }
}
