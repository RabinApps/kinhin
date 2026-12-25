use std::path::PathBuf;
use std::sync::Mutex;

use async_trait::async_trait;
use kinhin_config::Task;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::{HostOs, InstanceNaming, Runtime as _, RuntimeId, ShellResult};
use kinhin_runtimes::InstanceLedger;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::os::{Call, FaultyOs};
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use tempfile::TempDir;
use tokio::time::sleep;

use super::super::script::{END_ALL, HANDED_ON, PREPARE};
use super::*;
use crate::tasks::samples::{TestClock, log, redactor};
use crate::tasks::{DockerPlace, DockerSource};

/// What a command does whose arguments or script hold a text.
#[derive(Clone)]
enum Answer {
    Ends(i32, &'static str, &'static str),
    /// It ends with 137 after that many minutes.
    Takes(u64),
    /// It goes on until it is cancelled.
    Hangs,
    /// There is no `docker`.
    Missing,
}

/// A `docker` that runs nothing, but answers as if.
#[derive(Default)]
struct FakeDocker {
    /// The first that fits counts.
    replies: Mutex<Vec<(&'static str, Answer)>>,
    /// The arguments and the script of each command.
    calls: Mutex<Vec<(String, String)>>,
}

#[async_trait]
impl CommandRunner for FakeDocker {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let script = command.input.as_ref().map(|input| input.expose().clone());
        let (script, line) = (
            String::from_utf8(script.unwrap_or_default()).unwrap(),
            command.arguments.join(" "),
        );
        self.calls.lock().unwrap().push((line.clone(), script.clone()));
        let replies = self.replies.lock().unwrap().clone();
        let planned = replies
            .into_iter()
            .find(|(text, _)| line.contains(text) || script.contains(text));
        let usual = Answer::Ends(0, if line.contains(PREPARE) { "7:8\nx86_64\n" } else { "" }, "");
        let (exit_code, stdout, stderr) = match planned.map_or(usual, |(_, answer)| answer) {
            Answer::Ends(code, stdout, stderr) => (code, stdout.to_owned(), stderr.to_owned()),
            Answer::Takes(minutes) => {
                sleep(Duration::from_mins(minutes)).await;
                (137, String::new(), String::new())
            }
            Answer::Hangs => {
                cancel.cancelled().await;
                return Err(CommandError::Cancelled);
            }
            Answer::Missing => {
                let source = std::io::ErrorKind::NotFound.into();
                let program = command.program.clone();
                return Err(CommandError::Launch { program, source });
            }
        };
        if !stdout.is_empty() {
            on_stdout(&stdout);
        }
        Ok(ShellResult {
            exit_code,
            stdout,
            stderr,
        })
    }
}

struct Source(DockerPlace);

impl DockerSource for Source {
    fn place(&self, _: &Task) -> Result<DockerPlace, StartError> {
        Ok(self.0.clone())
    }
}

struct Rig {
    disk: TempDir,
    os: Arc<FaultyOs>,
    docker: Arc<FakeDocker>,
    runtime: Arc<FakeRuntime>,
    tester: WorkflowTester,
    /// What happened, one line each.
    events: Vec<String>,
}

fn rig() -> Rig {
    let disk = TempDir::new().unwrap();
    let (os, clock, redactor) = (Arc::new(FaultyOs::new()), TestClock::noon(), redactor());
    let log = log(&redactor);
    let docker = Arc::new(FakeDocker::default());
    let runtime = Arc::new(FakeRuntime::new(RuntimeId::Docker));
    let place = DockerPlace {
        runtime: runtime.clone(),
        program: PathBuf::from("/bin/docker"),
        image: "ci:1".to_owned(),
        boot_timeout: Duration::from_mins(3),
        total: 2,
    };
    let ledger = InstanceLedger::new(disk.path().join("instances"), os.clone(), log.clone());
    let executor = DockerExecutor {
        source: Arc::new(Source(place)),
        leftovers: runtime.clone(),
        commands: docker.clone(),
        ledger: Arc::new(ledger),
        fleet: InstanceNaming::default(),
        os: os.clone(),
        system: HostOs::Linux,
        clock,
        redactor,
        log,
    };
    Rig {
        disk,
        os,
        docker,
        runtime,
        tester: WorkflowTester { docker: executor },
        events: Vec::new(),
    }
}

/// An event in one line.
fn told(event: WorkflowEvent<'_>) -> String {
    match event {
        WorkflowEvent::JobStarted(job) => format!("> {}", job.id),
        WorkflowEvent::JobFinished(job) => format!("< {} {:?}", job.id, job.state),
        WorkflowEvent::StepStarted(name) => format!("- {name}"),
        WorkflowEvent::StepOutput(text) => format!("| {text}"),
        WorkflowEvent::StepFinished(name, state) => format!("= {name} {state:?}"),
        WorkflowEvent::Notice(text) => format!("! {text}"),
    }
}

impl Rig {
    fn on(&self, text: &'static str, answer: Answer) {
        self.docker.replies.lock().unwrap().push((text, answer));
    }

    async fn run(&mut self, yaml: &str, asked: Option<&str>) -> Result<WorkflowReport, WorkflowProblem> {
        self.run_until(yaml, asked, &CancellationToken::new()).await
    }

    /// Runs `yaml`. No container may be left, whatever comes of it.
    async fn run_until(
        &mut self,
        yaml: &str,
        asked: Option<&str>,
        cancel: &CancellationToken,
    ) -> Result<WorkflowReport, WorkflowProblem> {
        let folder = self.disk.path().join("project");
        std::fs::create_dir_all(&folder).unwrap();
        let document = WorkflowDocument::parse(yaml.as_bytes(), &folder.join("ci.yml")).unwrap();
        let (source, events) = (WorkflowSource { document, folder }, &mut self.events);
        let mut on_event = |event: WorkflowEvent<'_>| events.push(told(event));
        let ended = self.tester.run(&source, asked, cancel, &mut on_event).await;
        assert_eq!(self.runtime.existing_instance_ids().await.unwrap(), []);
        assert!(self.tester.docker.ledger.live().unwrap().is_empty());
        ended
    }

    /// The scripts of the steps.
    fn scripts(&self) -> Vec<String> {
        let calls = self.docker.calls.lock().unwrap();
        let steps = calls.iter().filter(|(line, _)| line.contains("exec \"$@\""));
        steps.map(|(_, script)| script.clone()).collect()
    }
}

fn states(report: &WorkflowReport) -> Vec<PipelineStepState> {
    report.jobs.iter().map(|job| job.state).collect()
}

fn steps(report: &WorkflowReport) -> Vec<PipelineStepState> {
    let steps = report.jobs.iter().flat_map(|job| &job.steps);
    steps.map(|step| step.state).collect()
}

use PipelineStepState::{Failed, Skipped, Succeeded};

/// `LocalWorkflowRunnerTests`, the plain case.
#[tokio::test(start_paused = true)]
async fn a_job_runs_in_a_container_with_a_copy_of_the_folder() {
    let mut rig = rig();
    rig.on("make test", Answer::Ends(0, "fine\n", ""));
    let yaml = "name: CI\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n      - name: Test\n        run: make test\n";
    let report = rig.run(yaml, None).await.unwrap();
    assert_eq!((states(&report), steps(&report)), (vec![Succeeded], vec![Succeeded; 2]));
    assert_eq!(
        (report.name.as_str(), report.notices.as_slice()),
        ("CI", &[ISOLATION.to_owned()][..])
    );
    let test = &report.jobs[0].steps[1];
    assert_eq!((test.output.as_deref(), test.notices.len()), (Some("fine\n"), 0));
    assert!(test.started_at.is_some() && report.jobs[0].duration.is_some());
    let checkout = "uses: actions/checkout@v4 treated as a no-op (the folder is already there)";
    let expected = [
        &format!("! {ISOLATION}"),
        "> test",
        &format!("! actions/checkout@v4: {checkout}"),
        "= actions/checkout@v4 Succeeded",
        "- Test",
        "| fine\n",
        "= Test Succeeded",
        "< test Succeeded",
    ];
    assert_eq!(rig.events, expected);
    let calls = rig.docker.calls.lock().unwrap();
    let copy = format!("cp -- {} kinhintask-", rig.disk.path().join("project").display());
    let copy = calls.iter().find(|(line, _)| line.starts_with(&copy)).unwrap();
    let container = copy
        .0
        .rsplit_once(' ')
        .unwrap()
        .1
        .trim_end_matches(":/kinhin-workspace");
    let hand_over = format!("exec --user 0 {container} chown -R -h -- 7:8 /kinhin-workspace");
    assert!(calls.iter().any(|(line, _)| *line == hand_over), "{calls:?}");
}

#[tokio::test(start_paused = true)]
async fn variables_and_folders_reach_the_step() {
    let mut rig = rig();
    rig.on(HANDED_ON, Answer::Ends(0, "FROM=before\nX<<EOF\n\0/tools\n", ""));
    let yaml = "env: {A: w, B: '${{ runner.arch }}'}
jobs:
  a:
    env: {A: j}
    if: ${{ always() }}
    defaults: {run: {working-directory: sub}}
    steps:
      - run: one
      - run: two ${{ env.FROM }} ${{ secrets.X }}
        env: {A: s}
        shell: sh
        working-directory: ${{ env.A }}/x
";
    let report = rig.run(yaml, None).await.unwrap();
    assert_eq!(states(&report), [Succeeded]);
    assert_eq!(
        report.jobs[0].notices,
        ["the `if:` of a job is not read, so this one runs"]
    );
    assert!(
        rig.events
            .contains(&"! the `if:` of a job is not read, so this one runs".to_owned())
    );
    let given = "export A='j'
export B='X64'
export CI='true'
export GITHUB_ACTIONS='true'
export GITHUB_ENV='/tmp/kinhin-workflow/env'
export GITHUB_PATH='/tmp/kinhin-workflow/path'
export GITHUB_WORKSPACE='/kinhin-workspace'
export RUNNER_ARCH='X64'
export RUNNER_OS='Linux'
";
    let scripts = rig.scripts();
    assert_eq!(scripts[0], format!("{given}one\n"));
    let second = given.replace("export GITHUB_ACTIONS", "export FROM='before'\nexport GITHUB_ACTIONS");
    let start = format!("{second}export PATH='/tools':\"$PATH\"\nexport A='s'\ntwo before ");
    assert_eq!(scripts[1].strip_prefix(&start), Some("\n"));
    let notices = &report.jobs[0].steps[1].notices;
    assert_eq!(notices.len(), 2, "{notices:?}");
    assert_eq!(notices[1], "multiline GITHUB_ENV entries are not supported");
    let calls = rig.docker.calls.lock().unwrap();
    let folders = ["/kinhin-workspace/sub /bin/bash", "/kinhin-workspace/s/x /bin/sh -e"];
    for folder in folders {
        assert!(
            calls.iter().any(|(line, _)| line.contains(folder)),
            "{folder}: {calls:?}"
        );
    }
}

#[tokio::test(start_paused = true)]
async fn a_failure_ends_the_job_and_those_after_it() {
    let mut rig = rig();
    rig.on("break", Answer::Ends(2, "out\n", "the container is gone"));
    let yaml = "jobs:
  a:
    steps: [{run: break}, {run: never}, {run: tidy, if: always()}, {run: x, if: github.ref == 'x'}]
  b: {needs: a, steps: [{run: x}]}
  c: {steps: [{run: x}]}
";
    let report = rig.run(yaml, None).await.unwrap();
    assert_eq!(states(&report), [Failed, Skipped, Skipped]);
    assert_eq!(steps(&report), [Failed, Skipped, Succeeded, Skipped]);
    assert_eq!(
        report.jobs[0].steps[0].output.as_deref(),
        Some("out\nthe container is gone")
    );
    let why: Vec<_> = report.jobs.iter().flat_map(|job| job.notices.clone()).collect();
    assert_eq!(
        why,
        [
            "skipped because a dependency did not succeed",
            "skipped because an earlier job failed"
        ]
    );
    assert_eq!(rig.scripts().len(), 2);
    let partial = "1 job/step(s) skipped as unsupported: the result is partial, not a pass";
    assert_eq!(report.notices.last().unwrap(), partial);
}

#[tokio::test(start_paused = true)]
async fn a_step_or_a_job_may_fail_when_the_workflow_says_so() {
    let mut rig = rig();
    rig.on("break", Answer::Ends(1, "", ""));
    let yaml = "jobs:
  a: {steps: [{run: break, continue-on-error: true}, {run: x}]}
  b: {continue-on-error: true, steps: [{run: break}, {run: never}]}
  c: {steps: [{run: break}, {run: break, if: always(), continue-on-error: true}, {run: never}]}
";
    let report = rig.run(yaml, None).await.unwrap();
    assert_eq!(states(&report), [Succeeded, Succeeded, Failed]);
    let expected = [Failed, Succeeded, Failed, Skipped, Failed, Failed, Skipped];
    assert_eq!(steps(&report), expected);
    assert_eq!(report.jobs[0].steps[0].output, None);
}

#[tokio::test(start_paused = true)]
async fn what_kinhin_cannot_do_is_skipped_and_said() {
    let mut rig = rig();
    let yaml = "jobs:
  a: {steps: [{uses: 'actions/cache@v4'}, {name: Nothing}]}
  b: {needs: a, steps: []}
  c: {services: {db: {image: x}}, steps: [{run: x}]}
";
    let report = rig.run(yaml, None).await.unwrap();
    assert_eq!(
        (states(&report), steps(&report)),
        (vec![Succeeded, Skipped, Skipped], vec![Skipped; 2])
    );
    let why: Vec<_> = report.jobs[0]
        .steps
        .iter()
        .flat_map(|step| step.notices.clone())
        .collect();
    let action = "uses: actions/cache@v4 skipped (third-party actions are not supported)";
    assert_eq!(why, [action, "step has neither run nor uses"]);
    assert_eq!(unsupported(&report.jobs).len(), 2);
}

#[tokio::test(start_paused = true)]
async fn one_job_runs_without_those_it_needs() {
    let mut rig = rig();
    let yaml = "jobs:\n  a: {steps: [{run: x}]}\n  b: {needs: a, steps: [{run: y}]}\n";
    let report = rig.run(yaml, Some("b")).await.unwrap();
    assert_eq!(states(&report), [Succeeded]);
    assert_eq!(report.notices[1], "--job b selected; its needs were not run");
    let refusal = rig.run(yaml, Some("z")).await.unwrap_err().to_string();
    assert_eq!(refusal, "no job named or keyed 'z'; jobs: a, b");
}

#[tokio::test(start_paused = true)]
async fn a_step_that_takes_too_long_is_ended_with_all_it_started() {
    let mut rig = rig();
    rig.on("forever", Answer::Takes(2));
    let yaml =
        "jobs: {a: {timeout-minutes: 9, steps: [{run: forever, timeout-minutes: 2}, {run: forever, if: always()}]}}";
    let report = rig.run(yaml, None).await.unwrap();
    let late = "the step took longer than 2 minute(s) and was ended";
    assert_eq!(report.jobs[0].steps[0].notices, [late]);
    // This one failed long before its time was over.
    assert_eq!(report.jobs[0].steps[1].notices.len(), 0);
    assert!(rig.events.iter().any(|event| event.ends_with(late)));
    let calls = rig.docker.calls.lock().unwrap();
    assert_eq!(calls.iter().filter(|(line, _)| line.contains(END_ALL)).count(), 1);
}

#[tokio::test(start_paused = true)]
async fn a_docker_that_goes_fails_the_step() {
    let mut rig = rig();
    rig.on("lost", Answer::Missing);
    rig.on("late", Answer::Takes(1));
    rig.on(END_ALL, Answer::Missing);
    rig.on(HANDED_ON, Answer::Ends(1, "", "no such container"));
    let yaml = "jobs: {a: {steps: [{run: lost}, {run: late, if: always(), timeout-minutes: 1}]}}";
    let report = rig.run(yaml, None).await.unwrap();
    let steps = &report.jobs[0].steps;
    let (lost, late) = (&steps[0], &steps[1]);
    assert_eq!((lost.state, late.state), (Failed, Failed));
    assert!(
        lost.notices[0].starts_with("shell failed: Failed to launch process"),
        "{lost:?}"
    );
    assert_eq!(lost.notices[1], "reading GITHUB_ENV failed: exit 1: no such container");
    assert!(late.notices[1].starts_with("Failed to launch process"), "{late:?}");
}

#[tokio::test(start_paused = true)]
async fn only_the_end_of_a_long_output_is_kept_and_masked() {
    let mut rig = rig();
    let long: &'static str = Box::leak(format!("start{}", "é".repeat(LONGEST_OUTPUT)).into_boxed_str());
    rig.on("long", Answer::Ends(0, long, ""));
    rig.on("leak", Answer::Ends(0, "it is hunter2hunter2\n", ""));
    rig.tester.docker.redactor.register_secret("hunter2hunter2");
    let report = rig
        .run("jobs: {a: {steps: [{run: long}, {run: leak}]}}", None)
        .await
        .unwrap();
    let steps = &report.jobs[0].steps;
    assert_eq!(steps[0].output.as_deref(), long.strip_prefix("start"));
    assert!(!steps[1].output.as_deref().unwrap().contains("hunter2"));
    assert!(!rig.events.concat().contains("hunter2"));
}

#[tokio::test(start_paused = true)]
async fn without_a_container_nothing_runs() {
    let yaml = "jobs: {a: {steps: [{run: x}]}}";
    for (text, answer, expected) in [
        (
            "cp --",
            Answer::Ends(1, "", "no space"),
            "copying the folder failed: exit 1: no space",
        ),
        (
            "chown",
            Answer::Ends(1, "", "no chown"),
            "handing over the folder failed: exit 1: no chown",
        ),
        (PREPARE, Answer::Missing, "Failed to launch process"),
        (
            "ps --format",
            Answer::Ends(1, "", "no daemon"),
            "docker: listing containers failed: exit 1: no daemon",
        ),
    ] {
        let mut rig = rig();
        rig.on(text, answer);
        let error = rig.run(yaml, None).await.unwrap_err().to_string();
        let expected = format!("no container for the job 'a': {expected}");
        assert!(error.starts_with(&expected), "{error}");
        assert_eq!(rig.scripts().len(), 0);
    }
    let mut rig = rig();
    let provision = RuntimeOperation::Provision;
    rig.runtime
        .control()
        .fail_next(provision, || FakeError::new("no image").into());
    let error = rig.run(yaml, None).await.unwrap_err().to_string();
    assert_eq!(error, "no container for the job 'a': no image");
    let missing = || FakeError::new("Unable to find image 'ci:1' locally").into();
    rig.runtime.control().fail_next(provision, missing);
    let error = rig.run(yaml, None).await.unwrap_err().to_string();
    assert!(
        error.ends_with(" locally\nMake the image with: kinhin image prepare --docker"),
        "{error}"
    );
    rig.os.fail(Call::Random, 1, std::io::ErrorKind::Other);
    let error = rig.run(yaml, None).await.unwrap_err().to_string();
    assert!(error.starts_with("no container for the job 'a': "), "{error}");
}

#[tokio::test(start_paused = true)]
async fn what_the_start_waits_for_is_said() {
    let mut rig = rig();
    rig.on("image inspect", Answer::Ends(1, "", "No such image"));
    rig.on("uname -m", Answer::Ends(0, "0:0\naarch64\n", ""));
    let yaml = "jobs: {a: {steps: [{run: 'on ${{ runner.arch }}'}]}}";
    assert_eq!(states(&rig.run(yaml, None).await.unwrap()), [Succeeded]);
    assert!(rig.events[2].starts_with("! Building the firewall"), "{:?}", rig.events);
    assert!(rig.scripts()[0].ends_with("\non ARM64\n"));
    rig.docker.replies.lock().unwrap().clear();
    rig.on("uname -m", Answer::Ends(0, "0:0\nriscv64\n", ""));
    rig.run(yaml, None).await.unwrap();
    assert!(rig.scripts()[1].ends_with("\non riscv64\n"));
}

#[tokio::test(start_paused = true)]
async fn a_job_waits_for_room_but_not_forever() {
    let mut rig = rig();
    rig.on("ps --format", Answer::Ends(0, "kinhintask-a-1\nkinhintask-b-1\n", ""));
    let error = rig
        .run("jobs: {a: {steps: [{run: x}]}}", None)
        .await
        .unwrap_err()
        .to_string();
    let start = "no container for the job 'a': no free instance slot: ";
    let why = error.strip_prefix(start).unwrap();
    assert_eq!(rig.events[2..], [format!("! {why}")]);
}

#[tokio::test(start_paused = true)]
async fn a_folder_that_cannot_be_read_is_not_copied() {
    let mut rig = rig();
    rig.os.fail(Call::ReadDir, 1, std::io::ErrorKind::PermissionDenied);
    let error = rig
        .run("jobs: {a: {steps: [{run: x}]}}", None)
        .await
        .unwrap_err()
        .to_string();
    assert!(error.contains(" cannot be copied into a container: "), "{error}");
    assert!(rig.events.is_empty());
}

#[tokio::test(start_paused = true)]
async fn cancelling_ends_it_wherever_it_is() {
    let yaml = "jobs: {a: {steps: [{run: forever, timeout-minutes: 1}, {run: never}]}}";
    for text in ["ps --format", "cp --", "forever", HANDED_ON, END_ALL] {
        let mut rig = rig();
        rig.on(text, Answer::Hangs);
        rig.on("forever", Answer::Takes(1));
        let cancel = CancellationToken::new();
        let stopping = async {
            sleep(Duration::from_mins(3)).await;
            cancel.cancel();
        };
        let (ended, ()) = tokio::join!(rig.run_until(yaml, None, &cancel), stopping);
        assert_eq!(ended.unwrap_err(), WorkflowProblem::Cancelled, "{text}");
        assert!(!rig.scripts().iter().any(|script| script.contains("never")), "{text}");
    }
}

#[test]
fn each_event_has_a_line() {
    use PipelineStepState::{Cancelled, Pending, Running};

    let document = WorkflowDocument::parse(b"jobs: {a: {steps: []}}", std::path::Path::new("/ci.yml")).unwrap();
    let skipped = JobReport::skipped("a", "A", String::new(), false);
    let lines = [
        WorkflowEvent::JobStarted(&document.jobs[0]),
        WorkflowEvent::StepStarted("Test"),
        WorkflowEvent::StepOutput("fine"),
        WorkflowEvent::Notice("slow"),
        WorkflowEvent::JobFinished(&skipped),
    ];
    let lines = lines.map(|event| event.to_string());
    assert_eq!(
        lines,
        ["▸ job 'a'", "  ▸ Test", "fine", "  note: slow", "  job 'a': skipped"]
    );
    let states = [Pending, Running, Succeeded, Failed, Skipped, Cancelled];
    let ends = states.map(|state| WorkflowEvent::StepFinished("x", state).to_string());
    assert_eq!(ends, ["    ○ x", "    ◐ x", "    ✓ x", "    ✕ x", "    – x", "    ⊘ x"]);
}
