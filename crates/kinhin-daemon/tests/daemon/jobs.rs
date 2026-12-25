//! Long work on the machine, as a client starts, follows and cancels it.

use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_config::LINUX_IMAGE;
use kinhin_daemon::{Client, ContainerFindings};
use kinhin_domain::{HostOs, RuntimeHealth};
use kinhin_schema::rpc::{HostInfoReply, JobStartReply, JobStatusReply, MachineJobKind, MachineJobState, RpcMethod};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use serde_json::{Value, json};

use crate::calls::refusal;
use crate::images::{has_call, with_docker, with_tart};
use crate::machine::install as install_program;
use crate::world::{CONFIG, World, ask, mac, read, until};

const SECRET: &str = "hunter2-hunter2";

/// Starts `job` and returns its id.
pub async fn start(client: &Client, job: Value) -> String {
    let answer = client.command_with(RpcMethod::JobStart, &job).await.unwrap();
    read::<JobStartReply>(answer).id
}

pub async fn status(client: &Client, asked: Value) -> JobStatusReply {
    read(client.command_with(RpcMethod::JobStatus, &asked).await.unwrap())
}

/// How the job `id` ended.
pub async fn end_of(client: &Client, id: &str) -> JobStatusReply {
    let asked = || status(client, json!({"id": id}));
    until("the job ends", async || asked().await.state != MachineJobState::Running).await;
    asked().await
}

pub async fn cancel(client: &Client, id: &str) {
    let asked = json!({"id": id});
    client.command_with(RpcMethod::JobCancel, &asked).await.unwrap();
}

/// Programs that are there. `later` is there once a command has run.
fn find_tools(world: &World, there: &'static [&'static str], later: &'static str) {
    let runner = Arc::clone(&world.outside.task_commands);
    world.outside.tools.lock().unwrap().1 = Arc::new(move |name| {
        let is_there = there.contains(&name) || (name == later && !runner.calls().is_empty());
        is_there.then(|| format!("/opt/{name}").into())
    });
}

fn lines(runner: &FakeRunner) -> Vec<String> {
    runner.calls().iter().map(|call| call.join(" ")).collect()
}

fn install(runtime: &str) -> Value {
    json!({"kind": "install", "runtime": runtime})
}

pub fn image(runtime: &str) -> Value {
    json!({"kind": "prepare_image", "runtime": runtime})
}

#[tokio::test]
async fn a_tool_is_installed_and_followed() {
    let world = World::new();
    find_tools(&world, &["brew"], "docker");
    world.redactor.register_secret(SECRET);
    let said = format!("==> Downloading\rwith {SECRET}\n\u{1b}[1mPouring\u{1b}[0m");
    world.outside.task_commands.on("install", [Reply::says(said)]);
    let daemon = world.start().await;
    let client = &daemon.client;
    // There was none yet.
    let answer = client.command(RpcMethod::JobStatus, None).await.unwrap();
    assert!(answer.payload.is_none());

    let id = start(
        client,
        json!({"kind": "install", "runtime": "docker", "method": "orbstack"}),
    )
    .await;
    let ended = end_of(client, &id).await;
    assert_eq!(ended.state, MachineJobState::Succeeded);
    assert_eq!(ended.kind, MachineJobKind::Install);
    assert_eq!((ended.problem, ended.command), (None, None));
    assert_eq!(ended.lines[0], "installing OrbStack: brew install --cask orbstack");
    assert_eq!(ended.lines[2..], ["with [REDACTED]", "Pouring", "installed Docker"]);
    assert_eq!((ended.next_line, ended.dropped_lines), (5, 0));
    assert_eq!(
        lines(&world.outside.task_commands),
        ["/opt/brew install --cask orbstack"]
    );
    // From where a client was, without an id too.
    let rest = status(client, json!({"afterLine": 4})).await;
    assert_eq!((rest.id, rest.lines), (id, vec!["installed Docker".to_owned()]));

    let error = refusal(client, RpcMethod::JobCancel, &json!({"id": "x"})).await;
    assert_eq!(error, "no job matches 'x'");
    let error = refusal(client, RpcMethod::JobStatus, &json!({"id": "x"})).await;
    assert_eq!(error, "no job matches 'x'");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_command_that_fails_can_be_run_in_a_terminal() {
    let world = World::new();
    find_tools(&world, &["brew"], "docker");
    world
        .outside
        .task_commands
        .on("install", [Reply::fails(1, "Error: no network")]);
    let daemon = world.start().await;
    let id = start(&daemon.client, install("docker")).await;
    let ended = end_of(&daemon.client, &id).await;
    assert_eq!(ended.state, MachineJobState::Failed);
    let command = "brew install --cask docker-desktop";
    assert_eq!(ended.command.as_deref(), Some(command));
    assert_eq!(ended.problem.unwrap(), format!("{command} failed: Error: no network"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn one_goes_on_at_a_time_until_it_is_cancelled() {
    let world = World::new();
    find_tools(&world, &["brew"], "");
    world.outside.task_commands.on("install", [Reply::Hangs]);
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(client, install("docker")).await;
    assert_eq!(daemon.status().await.machine_job, Some(MachineJobKind::Install));
    let error = refusal(client, RpcMethod::JobStart, &install("docker")).await;
    let busy = "the daemon is already busy with 'installing a tool': wait for its end, or cancel it";
    assert_eq!(error, busy);
    cancel(client, &id).await;
    let ended = end_of(client, &id).await;
    assert_eq!((ended.state, ended.problem), (MachineJobState::Cancelled, None));
    assert!(ended.ended_at.is_some());
    assert_eq!(daemon.status().await.machine_job, None);
    // It is still known, and there is nothing left to do.
    cancel(client, &id).await;

    // The end of the daemon is the end of its work.
    start(client, install("docker")).await;
    let log = daemon.log.clone();
    daemon.end().await.unwrap();
    let cancelled = "installing a tool was cancelled";
    let ends = log
        .recent(5_000)
        .iter()
        .filter(|entry| entry.message == cancelled)
        .count();
    assert_eq!(ends, 2);
}

#[tokio::test]
async fn what_cannot_work_is_refused_at_once() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let refused = async |job| refusal(client, RpcMethod::JobStart, &job).await;
    let service = || json!({"kind": "start_container_service"});
    assert!(
        refused(install("docker"))
            .await
            .starts_with("Homebrew isn't installed.")
    );
    let method = json!({"kind": "install", "runtime": "tart", "method": "curl"});
    assert_eq!(
        refused(method).await,
        "'curl' is not a way to install tart. Use one of: brew"
    );
    assert_eq!(refused(service()).await, "Apple container is not installed.");
    world.outside.tools.lock().unwrap().0.os = HostOs::Linux;
    let error = refused(service()).await;
    assert_eq!(error, "Apple container needs a Mac with Apple silicon.");

    // A daemon that is about to end starts nothing.
    client.command(RpcMethod::Drain, None).await.unwrap();
    let error = refused(install("docker")).await;
    assert_eq!(error, "the daemon is about to restart, so it starts nothing new");
    assert!(
        client
            .command(RpcMethod::JobStatus, None)
            .await
            .unwrap()
            .payload
            .is_none()
    );
    daemon.end().await.unwrap();
}

/// What is found of a `container` that works.
pub fn working() -> ContainerFindings {
    ContainerFindings {
        program: Some("/opt/container".into()),
        health: RuntimeHealth::Ready,
        blocked: None,
        has_kernel: true,
        missing_images: Some(Ok(Vec::new())),
    }
}

#[tokio::test]
async fn the_container_service_is_started_and_looked_at() {
    let world = World::new();
    find_tools(&world, &["container"], "");
    let runner = &world.outside.task_commands;
    runner.on(
        "start",
        [
            Reply::says("Installing kernel\n"),
            Reply::says(""),
            Reply::fails(1, "no space left"),
        ],
    );
    *world.outside.container.lock().unwrap() = Some(working());
    let daemon = world.start().await;
    let client = &daemon.client;
    let service = json!({"kind": "start_container_service"});
    let command = "container system start --enable-kernel-install";

    let id = start(client, service.clone()).await;
    let ended = end_of(client, &id).await;
    assert_eq!(ended.state, MachineJobState::Succeeded);
    assert_eq!(
        ended.lines,
        [command, "Installing kernel", "the container service runs"]
    );
    assert_eq!(lines(runner), [format!("/opt/{command}")]);

    // The command says that all is well, and it is not.
    let without = ContainerFindings {
        has_kernel: false,
        ..working()
    };
    *world.outside.container.lock().unwrap() = Some(without);
    let id = start(client, service.clone()).await;
    let ended = end_of(client, &id).await;
    assert_eq!((ended.state, ended.command), (MachineJobState::Failed, None));
    assert!(ended.problem.unwrap().starts_with("no Linux kernel is installed"));

    let id = start(client, service.clone()).await;
    let ended = end_of(client, &id).await;
    assert_eq!(ended.problem.unwrap(), format!("{command} failed: no space left"));
    assert_eq!(ended.command.as_deref(), Some(command));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_image_for_docker_is_made() {
    let world = World::new();
    let runner = with_docker(&world);
    // A Mac also has images for Tart.
    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::Linux;
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(client, image("docker")).await;
    let ended = end_of(client, &id).await;
    assert_eq!((ended.state, ended.problem), (MachineJobState::Succeeded, None));
    assert_eq!(ended.image.as_deref(), Some("runner"));
    assert_eq!(ended.lines.last().unwrap(), "the image is ready");
    assert!(ended.lines.len() > 1, "{:?}", ended.lines);

    let other = json!({"kind": "prepare_image", "runtime": "docker", "image": "other"});
    let error = refusal(client, RpcMethod::JobStart, &other).await;
    assert_eq!(error, "the config has no image 'other' for docker");
    let error = refusal(client, RpcMethod::JobStart, &image("tart")).await;
    assert_eq!(error, "this kinhin makes no images for tart on this machine");

    // The container that it is made in goes, whatever happens.
    let removals = || lines(&runner).iter().filter(|line| line.contains(" rm ")).count();
    let before = removals();
    runner.on("commit", [Reply::Hangs]);
    let id = start(client, image("docker")).await;
    until("it is at its last step", async || {
        lines(&runner).iter().filter(|line| line.contains(" commit ")).count() > 1
    })
    .await;
    cancel(client, &id).await;
    assert_eq!(end_of(client, &id).await.state, MachineJobState::Cancelled);
    assert!(removals() > before);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_image_that_cannot_be_made_says_why() {
    let world = World::new();
    let runner = with_docker(&world);
    runner.on("run", [Reply::fails(1, "no such image")]);
    let daemon = world.start().await;
    let id = start(&daemon.client, image("docker")).await;
    let ended = end_of(&daemon.client, &id).await;
    assert_eq!((ended.state, ended.command), (MachineJobState::Failed, None));
    assert!(ended.problem.unwrap().contains("no such image"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_image_of_vms_is_made() {
    let world = World::empty();
    let runner = with_tart(&world, &["my-base", "vm"], "image: vm\nbase_image: my-base\n");
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(
        client,
        json!({"kind": "prepare_image", "runtime": "tart", "image": "vm"}),
    )
    .await;
    let ended = end_of(client, &id).await;
    assert_eq!((ended.state, ended.problem), (MachineJobState::Succeeded, None));
    assert_eq!(ended.image.as_deref(), Some("vm"));
    assert!(
        ended.lines.iter().any(|line| line == "booting scratch VM"),
        "{:?}",
        ended.lines
    );
    assert!(has_call(&runner, &["clone", "my-base"]));
    let newest: JobStatusReply = ask(client, RpcMethod::JobStatus).await;
    assert_eq!(newest.id, id);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_container_service_keeps_everything_where_the_config_says() {
    let world = World::new();
    find_tools(&world, &["container"], "");
    *world.outside.container.lock().unwrap() = Some(working());
    let runner = &world.outside.task_commands;
    let daemon = world.start().await;
    let configure = |root: &str| world.configure(&format!("{CONFIG}container_app_root: '{root}'\n"));
    let run = async || {
        let id = start(&daemon.client, json!({"kind": "start_container_service"})).await;
        end_of(&daemon.client, &id).await
    };
    configure("/kinhin test/apple");
    let ended = run().await;
    let command = "container system start --app-root '/kinhin test/apple' --enable-kernel-install";
    assert_eq!(
        (ended.state, ended.lines[0].as_str()),
        (MachineJobState::Succeeded, command)
    );
    let call = runner.calls().pop().unwrap();
    assert_eq!(call[3..5], ["--app-root", "/kinhin test/apple"]);

    // The service would make the folder on the disk of the system.
    configure("/Volumes/kinhin-test-away/apple");
    let asked = runner.calls().len();
    let ended = run().await;
    let problem = ended.problem.unwrap();
    assert!(
        problem.contains("the volume /Volumes/kinhin-test-away is not mounted"),
        "{problem}"
    );
    assert_eq!((ended.state, ended.command), (MachineJobState::Failed, None));
    assert_eq!(runner.calls().len(), asked);

    configure("/kinhin test/apple");
    let root = Path::new("/kinhin test/apple");
    world
        .os
        .before_for(root, Call::Metadata, 1, || panic!("the disk is gone"));
    let ended = run().await;
    assert_eq!((ended.state, ended.command), (MachineJobState::Failed, None));
    assert_eq!(runner.calls().len(), asked);
    drop(daemon.ask_to_end().await);
}

#[tokio::test]
async fn an_image_of_apple_containers_is_made() {
    for (section, usual) in [("container: {image: apple}\n", "apple"), ("", LINUX_IMAGE)] {
        let world = World::empty();
        let runner = with_tart(&world, &["vm"], &format!("image: vm\n{section}"));
        let folder = world.folder.path();
        install_program(folder, "container");
        *world.machine.lock().unwrap() = mac();
        world.outside.images.lock().unwrap().as_mut().unwrap().path = Some(folder.into());
        runner.on("build", [Reply::says("#5 installing\n")]);
        let daemon = world.start().await;
        let client = &daemon.client;
        let id = start(client, image("appleContainer")).await;
        let ended = end_of(client, &id).await;
        assert_eq!((ended.state, ended.problem), (MachineJobState::Succeeded, None));
        assert_eq!(ended.image.as_deref(), Some(usual));
        // The build is all there is to follow.
        assert!(
            ended.lines.iter().any(|line| line == "#5 installing"),
            "{:?}",
            ended.lines
        );
        let other = json!({"kind": "prepare_image", "runtime": "appleContainer", "image": "other"});
        let error = refusal(client, RpcMethod::JobStart, &other).await;
        assert_eq!(error, "the config has no image 'other' for appleContainer");
        daemon.end().await.unwrap();
    }
}

#[tokio::test]
async fn a_machine_that_cannot_be_looked_at_starts_nothing() {
    let world = World::new();
    with_docker(&world);
    let daemon = world.start().await;
    let client = &daemon.client;
    // The config was good when the daemon started.
    world.configure("docker: {image: ''}");
    let error = refusal(client, RpcMethod::JobStart, &image("docker")).await;
    assert!(error.contains("docker"), "{error}");
    world.outside.panics.store(true, Ordering::SeqCst);
    for job in [install("docker"), json!({"kind": "start_container_service"})] {
        let error = refusal(client, RpcMethod::JobStart, &job).await;
        assert!(error.contains("panicked"), "{error}");
    }
    world.outside.panics.store(false, Ordering::SeqCst);
    daemon.end().await.unwrap();
}

/// Nothing of the sandbox is on the search path of this daemon.
#[tokio::test]
async fn a_command_never_runs_without_a_sandbox() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let command = |arguments: Value| json!({"kind": "run_command", "arguments": arguments});
    let id = start(client, command(json!(["echo", "hunter2"]))).await;
    let ended = end_of(client, &id).await;
    assert_eq!(
        (ended.kind, ended.state),
        (MachineJobKind::RunCommand, MachineJobState::Failed)
    );
    assert!(ended.problem.unwrap().contains("sandbox"));
    assert_eq!((ended.lines, ended.runtime), (Vec::new(), None));
    let calls = lines(&world.outside.task_commands);
    assert!(!calls.iter().any(|line| line.contains("echo")), "{calls:?}");
    assert!(!daemon.logged("hunter2"));

    let error = refusal(client, RpcMethod::JobStart, &command(json!([]))).await;
    assert_eq!(error, "the command is empty: its first argument is the program");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_sandbox_is_not_installed_with_a_password() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    for part in ["engine", "users"] {
        let id = start(client, json!({"kind": "install_sandbox", "part": part})).await;
        let ended = end_of(client, &id).await;
        assert_eq!(
            (ended.kind, ended.state),
            (MachineJobKind::InstallSandbox, MachineJobState::Failed)
        );
        assert!(!ended.problem.unwrap().is_empty());
        // Windows has no sandbox, and Linux no users for it.
        let has_command = match part {
            "engine" => !cfg!(windows),
            _ => cfg!(target_os = "macos"),
        };
        assert_eq!(ended.command.is_some(), has_command, "{part}");
    }
    let calls = lines(&world.outside.task_commands);
    assert!(!calls.iter().any(|line| line.contains("sudo")), "{calls:?}");
    world.outside.panics.store(true, Ordering::SeqCst);
    let error = refusal(client, RpcMethod::JobStart, &json!({"kind": "install_sandbox"})).await;
    assert!(error.contains("panicked"), "{error}");
    world.outside.panics.store(false, Ordering::SeqCst);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn work_that_is_not_there_yet_is_named() {
    let world = World::new();
    let daemon = world.start().await;
    let error = refusal(&daemon.client, RpcMethod::JobStart, &json!({"kind": "dance"})).await;
    let why = "this version of kinhin has no job 'dance': it does not know such work";
    assert_eq!(error, why);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_reset_takes_the_word_and_leaves_the_daemon() {
    let world = World::new();
    world.write("eta.sqlite", "x");
    let daemon = world.start().await;
    let client = &daemon.client;
    let reset = |scope: &str| json!({"kind": "reset", "scope": scope});
    for (scope, why) in [
        ("daemon", "the daemon cannot remove itself"),
        ("all", "the daemon cannot remove itself"),
        ("sandbox", "removing the sandbox users takes an administrator"),
    ] {
        let mut asked = reset(scope);
        asked["confirmation"] = json!("reset");
        let error = refusal(client, RpcMethod::JobStart, &asked).await;
        assert_eq!(
            error,
            format!("{why}: run `kinhin reset --scope {scope}` in a terminal")
        );
    }
    let mut asked = reset("config");
    for word in ["", "yes", "Reset", "reset "] {
        asked["confirmation"] = json!(word);
        let error = refusal(client, RpcMethod::JobStart, &asked).await;
        assert_eq!(
            error,
            "nothing was changed: the confirmation has to be the word 'reset'"
        );
    }

    // Without the word it only says what would go.
    let id = start(client, reset("config")).await;
    let plan = end_of(client, &id).await;
    assert_eq!(
        (plan.kind, plan.state),
        (MachineJobKind::Reset, MachineJobState::Succeeded)
    );
    assert_eq!(plan.lines[0], "kinhin reset — Config & credentials");
    assert_eq!(plan.lines.last().unwrap(), "nothing was changed");
    assert!(world.file("config.yaml").exists());

    asked["confirmation"] = json!("reset");
    let id = start(client, asked).await;
    let ended = end_of(client, &id).await;
    assert!(!world.file("config.yaml").exists() && world.file("eta.sqlite").exists());
    // The tokens of this test are variables, which nobody can delete.
    let said = ended.lines.join("\n");
    assert!(
        said.starts_with(&plan.lines[..plan.lines.len() - 1].join("\n")),
        "{said}"
    );
    assert!(
        said.contains("stopped the fleet\nremoved config, logs and state"),
        "{said}"
    );
    assert_eq!(ended.command, None);
    assert_eq!((ended.state, ended.problem), (MachineJobState::Succeeded, None));
    let host: HostInfoReply = ask(client, RpcMethod::HostInfo).await;
    assert!(!host.setup_complete);
    daemon.end().await.unwrap();
}
