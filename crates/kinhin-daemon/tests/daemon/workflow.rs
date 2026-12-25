//! `workflow_read` and the job `test_workflow`. How the jobs of a workflow run has its tests in `kinhin-features`.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_daemon::{Client, Outside as _};
use kinhin_schema::rpc::{
    JobStatusReply, MachineJobKind, MachineJobState, PipelineStepState, RpcMethod, WorkflowReadReply,
    WorkflowReadRequest, WorkflowTestJob, WorkflowTestOutcome, WorkflowTestStatus,
};
use kinhin_testkit::command::Reply;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;
use serde_json::{Value, json};

use crate::calls::refusal;
use crate::jobs::{cancel, end_of, start, status};
use crate::machine::this_machine;
use crate::world::{CONFIG, World, read, until};

const SECRET: &str = "hunter2-hunter2";
/// What tells the first of kinhin's own commands in a container from a step.
const FILES: &str = "/tmp/kinhin-workflow";
const LOOSE: &str = "docker: {image: tools}\nisolation: shared\n";

/// A machine with a Docker that runs nothing, but answers as if, and `config` if there is one.
fn world(config: Option<&str>) -> World {
    let world = World::empty();
    if let Some(config) = config {
        world.configure(config);
    }
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/bin/docker"));
    let commands = &world.outside.task_commands;
    commands.on(FILES, [Reply::says("7:8\nx86_64\n"), Reply::says("")]);
    world
}

/// Writes `yaml` into a project and returns its path.
fn project(world: &World, yaml: &str) -> String {
    let folder = world.folder.path().join("project");
    fs::create_dir_all(folder.join(".git")).unwrap();
    let file = folder.join("ci.yml");
    fs::write(&file, yaml).unwrap();
    file.to_str().unwrap().to_owned()
}

fn asked(path: &str) -> Value {
    json!({"kind": "test_workflow", "path": path})
}

async fn test(client: &Client, path: &str) -> (JobStatusReply, WorkflowTestStatus) {
    let id = start(client, asked(path)).await;
    let ended = end_of(client, &id).await;
    let workflow = ended.workflow.clone().unwrap();
    (ended, workflow)
}

fn states(workflow: &WorkflowTestStatus) -> Vec<PipelineStepState> {
    workflow.jobs.iter().map(|job| job.state.clone()).collect()
}

#[tokio::test]
async fn a_workflow_is_read_before_it_runs() {
    let world = world(None);
    world.redactor.register_secret(SECRET);
    let yaml = format!(
        "name: CI {SECRET}\njobs:\n  unit: {{name: Unit tests, runs-on: ubuntu-latest, steps: [{{run: x}}, {{run: y}}]}}\n  \
         mac: {{runs-on: macos-15, steps: []}}\n"
    );
    let path = project(&world, &yaml);
    let daemon = world.start().await;
    let ask = WorkflowReadRequest { path: path.clone() };
    let answer = daemon.client.command_with(RpcMethod::WorkflowRead, &ask).await.unwrap();
    let found: WorkflowReadReply = read(answer);
    assert_eq!(
        (found.path.as_str(), found.name.as_str()),
        (path.as_str(), "CI [REDACTED]")
    );
    assert!(PathBuf::from(&found.folder).ends_with("project"), "{found:?}");
    let (unit, mac) = (&found.jobs[0], &found.jobs[1]);
    assert_eq!(
        (unit.id.as_str(), unit.name.as_str(), unit.steps),
        ("unit", "Unit tests", 2)
    );
    assert_eq!(
        (unit.runs_on.as_str(), unit.unsupported.as_deref()),
        ("ubuntu-latest", None)
    );
    assert!(mac.unsupported.is_some());
    let missing = WorkflowReadRequest {
        path: format!("{path}x"),
    };
    let why = refusal(&daemon.client, RpcMethod::WorkflowRead, &missing).await;
    assert!(why.starts_with("could not read ci.ymlx: "), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_test_that_passes_tells_what_it_did() {
    let world = world(None);
    let commands = &world.outside.task_commands;
    commands.on(
        "/kinhin-workspace/unit",
        [Reply::says(format!("one\nwith {SECRET}\ntwo"))],
    );
    world.redactor.register_secret(SECRET);
    let yaml = "jobs: {unit: {name: Unit tests, steps: [{name: Test, run: x, working-directory: unit}]}}";
    let path = project(&world, yaml);
    let daemon = world.start().await;
    let (ended, workflow) = test(&daemon.client, &path).await;
    assert_eq!(
        (ended.kind, ended.state),
        (MachineJobKind::TestWorkflow, MachineJobState::Succeeded)
    );
    let job = WorkflowTestJob {
        id: "unit".to_owned(),
        name: "Unit tests".to_owned(),
        state: PipelineStepState::Succeeded,
        duration_seconds: Some(0),
    };
    assert_eq!((workflow.path, workflow.jobs), (path, vec![job]));
    assert_eq!(workflow.outcome, Some(WorkflowTestOutcome::Succeeded));
    assert_eq!((workflow.notices.len(), workflow.unsupported_skips.len()), (1, 0));
    let expected = [
        "▸ job 'unit'",
        "  ▸ Test",
        "one",
        "with [REDACTED]",
        "two",
        "    ✓ Test",
        "  job 'unit': succeeded",
        "summary: succeeded · 1 job(s)",
    ];
    assert_eq!(ended.lines[1..], expected);
    // Without a config every runner is a strict one, which needs a kernel of its own.
    let containers = world.outside.task_containers.lock().unwrap().clone();
    assert_eq!(containers.last(), Some(&("kinhin-ci-linux".to_owned(), 2, false)));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_test_that_is_no_pass_is_a_failed_job() {
    let world = world(Some(LOOSE));
    let commands = &world.outside.task_commands;
    commands.on("/kinhin-workspace/break", [Reply::fails(1, "")]);
    let yaml = "jobs: {a: {steps: [{run: x, working-directory: break}]}, b: {steps: [{uses: a/b@v1}]}}";
    let path = project(&world, yaml);
    let daemon = world.start().await;
    let (ended, workflow) = test(&daemon.client, &path).await;
    assert_eq!(
        (ended.state, ended.problem.as_deref()),
        (MachineJobState::Failed, Some("1 job(s) failed"))
    );
    assert_eq!(
        states(&workflow),
        [PipelineStepState::Failed, PipelineStepState::Skipped]
    );
    assert_eq!(workflow.jobs[1].duration_seconds, None);
    assert_eq!(workflow.outcome, Some(WorkflowTestOutcome::Failed));

    // One job alone.
    let id = start(
        &daemon.client,
        json!({"kind": "test_workflow", "path": path, "job": "b"}),
    )
    .await;
    let ended = end_of(&daemon.client, &id).await;
    let workflow = ended.workflow.unwrap();
    assert_eq!(workflow.outcome, Some(WorkflowTestOutcome::Partial));
    let skip = "b / a/b@v1: uses: a/b@v1 skipped (third-party actions are not supported)";
    assert_eq!(workflow.unsupported_skips, [skip]);
    assert_eq!(ended.lines[ended.lines.len() - 2], format!("  unsupported: {skip}"));
    assert!(ended.problem.unwrap().contains("proves less than a pass"));
    let containers = world.outside.task_containers.lock().unwrap().clone();
    assert_eq!(containers.last(), Some(&("tools".to_owned(), 2, true)));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn one_strict_account_is_enough_for_a_kernel_of_its_own() {
    let world = world(Some(CONFIG));
    let strict = CONFIG.replacen("forge: gitea", "isolation: strict, forge: gitea", 1);
    assert_ne!(strict, CONFIG);
    let path = project(&world, "jobs: {a: {steps: [{run: x}]}}");
    let (workshop, _writer) = world.workshop();
    let source = workshop.read_workflow(path.as_ref(), false).unwrap();
    let cancel = tokio_util::sync::CancellationToken::new();
    for (config, is_shared) in [(CONFIG, true), (&strict, false)] {
        world.configure(config);
        let tester = workshop.workflow_tester();
        tester.run(&source, None, &cancel, &mut |_| {}).await.unwrap();
        let containers = world.outside.task_containers.lock().unwrap().clone();
        assert_eq!(containers.last().unwrap().2, is_shared, "{config}");
    }
    // Nobody knows what a broken config would ask for.
    for config in ["isolation: [", "\u{0}"] {
        world.configure(config);
        let ended = workshop
            .workflow_tester()
            .run(&source, None, &cancel, &mut |_| {})
            .await;
        let why = ended.unwrap_err().to_string();
        assert!(why.starts_with("no container for the job 'a': "), "{why}");
    }
}

#[tokio::test]
async fn what_cannot_run_is_told_at_once() {
    let world = world(None);
    let path = project(&world, "jobs: {a: {steps: []}}");
    let daemon = world.start().await;
    for (job, why) in [
        (asked("ci.yml"), "'ci.yml' is not a full path"),
        (
            json!({"kind": "test_workflow", "path": path, "job": "z"}),
            "no job named or keyed 'z'; jobs: a",
        ),
    ] {
        assert_eq!(refusal(&daemon.client, RpcMethod::JobStart, &job).await, why);
    }
    world.os.act_as(1_001);
    world.os.report_owner(1_002);
    let why = refusal(&daemon.client, RpcMethod::JobStart, &asked(&path)).await;
    assert!(
        why.ends_with(" belongs to another user, so this daemon does not run it"),
        "{why}"
    );
    assert!(world.outside.task_commands.calls().is_empty());
    daemon.end().await.unwrap();
}

/// A workflow can be tested before anything is set up, and what fits here depends on the disk.
#[test]
fn a_disk_is_measured_before_there_is_a_support_folder() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::default());
    let free = machine.free_disk_gb();
    machine.support = world.folder.path().join("not").join("yet");
    let resources = machine.resources();
    // Others use the disk too, so it is not the same number each time.
    assert_eq!(
        (free > 0, free > 0),
        (machine.free_disk_gb() > 0, resources.free_disk_gb > 0)
    );
}

#[tokio::test]
async fn cancelling_leaves_no_container() {
    let world = world(None);
    let commands = &world.outside.task_commands;
    commands.on("/kinhin-workspace/long", [Reply::Hangs]);
    let yaml = "jobs: {a: {steps: []}, b: {steps: [{run: x, working-directory: long}]}, c: {steps: [{run: x}]}}";
    let path = project(&world, yaml);
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(client, asked(&path)).await;
    until("the step runs", async || {
        let lines = status(client, json!({"id": id})).await.lines;
        lines.iter().any(|line| line == "  ▸ Run x")
    })
    .await;
    let running = status(client, json!({"id": id})).await.workflow.unwrap();
    let expected = [
        PipelineStepState::Skipped,
        PipelineStepState::Running,
        PipelineStepState::Pending,
    ];
    assert_eq!((states(&running), running.outcome), (expected.to_vec(), None));
    cancel(client, &id).await;
    let ended = end_of(client, &id).await;
    assert_eq!(ended.state, MachineJobState::Cancelled);
    let workflow = ended.workflow.unwrap();
    let expected = [
        PipelineStepState::Skipped,
        PipelineStepState::Cancelled,
        PipelineStepState::Cancelled,
    ];
    assert_eq!((states(&workflow), workflow.outcome), (expected.to_vec(), None));
    let left = kinhin_domain::Runtime::existing_instance_ids(&*world.outside.task_runtime).await;
    assert_eq!(left.unwrap(), []);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_job_without_a_container_never_ran() {
    let world = world(None);
    let runtime = &world.outside.task_runtime;
    let error = || FakeError::new("Unable to find image 'x' locally").into();
    runtime.control().fail_next(RuntimeOperation::Provision, error);
    let path = project(&world, "jobs: {a: {steps: [{run: x}]}, b: {steps: [{run: x}]}}");
    let daemon = world.start().await;
    let (ended, workflow) = test(&daemon.client, &path).await;
    assert_eq!(ended.state, MachineJobState::Failed);
    let why = "no container for the job 'a': Unable to find image 'x' locally\nMake the image with: kinhin image prepare \
               --docker";
    assert_eq!(ended.problem.as_deref(), Some(why));
    assert_eq!(
        states(&workflow),
        [PipelineStepState::Failed, PipelineStepState::Skipped]
    );
    assert_eq!(workflow.outcome, None);
    daemon.end().await.unwrap();
}
