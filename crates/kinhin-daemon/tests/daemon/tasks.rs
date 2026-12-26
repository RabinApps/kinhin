//! `tasks:` of a daemon. What runs when, and how, has its tests in `kinhin-features`.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use kinhin_core::log::Log;
use kinhin_daemon::Client;
use kinhin_domain::{Runtime, RuntimeId, Timestamp};
use kinhin_features::tasks::{RunReason, RunRecord, RunStatus, RunTrigger, TaskStore};
use kinhin_schema::rpc::{
    RpcMethod, TaskDetailReply, TaskEnabledRequest, TaskListReply, TaskListReplyTaskPlace, TaskLogReply,
    TaskNameRequest, TaskRunIdRequest, TaskRunRecord, TaskRunRecordStatus,
};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::RuntimeOperation;
use serde_json::json;
use tokio::time::{advance, pause};

use crate::calls::refusal;
use crate::world::{CONFIG, Running, World, ask, read, until};

/// It runs on every system.
const REPORT: &str = "{name: report, run: make report, isolation: shared, runtime: docker";

/// A daemon with Docker and these tasks.
fn world(tasks: &[&str]) -> World {
    let world = World::new();
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/bin/docker"));
    world.configure(&with(tasks));
    world
}

fn with(tasks: &[&str]) -> String {
    format!("{CONFIG}tasks: [{}]\n", tasks.join(", "))
}

fn named(name: &str) -> TaskNameRequest {
    let name = name.to_owned();
    TaskNameRequest { name }
}

fn with_id(id: &str) -> TaskRunIdRequest {
    let id = id.to_owned();
    TaskRunIdRequest { id }
}

async fn run(client: &Client, name: &str) {
    client.command_with(RpcMethod::TaskRun, &named(name)).await.unwrap();
}

async fn detail(client: &Client, name: &str) -> TaskDetailReply {
    read(client.command_with(RpcMethod::TaskDetail, &named(name)).await.unwrap())
}

/// The newest run of the task, once it has this status.
async fn newest(daemon: &Running, name: &str, status: TaskRunRecordStatus) -> TaskRunRecord {
    until("the run has the status", async || {
        let runs = detail(&daemon.client, name).await.runs;
        runs.first().is_some_and(|run| run.status == status)
    })
    .await;
    detail(&daemon.client, name).await.runs.remove(0)
}

fn store(world: &World, log: &Log) -> TaskStore {
    TaskStore::new(
        world.paths().state().join("tasks"),
        world.os.clone(),
        world.clock.clone(),
        log.clone(),
    )
}

#[tokio::test]
async fn a_task_runs_in_docker_when_a_client_wants_it() {
    let mut world = world(&[&format!(
        "{REPORT}, image: tools, secrets: {{KEY: {{keychain: other}}, SAME: {{keychain: api}}, API: {{keychain: api}}}}}}"
    )]);
    world
        .environment
        .push(("KINHIN_TOKEN_TASK_API", "an-api-key".to_owned()));
    world
        .environment
        .push(("KINHIN_TOKEN_TASK_OTHER", "another-key".to_owned()));
    world
        .outside
        .task_commands
        .on("-ls", [Reply::says(""), Reply::says("made it\n")]);
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    let run = newest(&daemon, "report", TaskRunRecordStatus::Succeeded).await;
    assert_eq!(
        (run.task.as_str(), run.exit_code, run.reason),
        ("report", Some(0), None)
    );
    let log = daemon
        .client
        .command_with(RpcMethod::TaskLog, &with_id(&run.id))
        .await
        .unwrap();
    let lines = vec!["made it".to_owned()];
    assert_eq!(
        read::<TaskLogReply>(log),
        TaskLogReply {
            lines,
            truncated: false
        }
    );
    let shown = detail(&daemon.client, "report").await;
    assert_eq!(shown.stored_secrets, ["api", "other"]);
    assert_eq!(shown.secrets_problem, None);
    assert_eq!(shown.summary.place, TaskListReplyTaskPlace::Docker);
    let containers = world.outside.task_containers.lock().unwrap().clone();
    // The first is for what dead processes left.
    assert_eq!(containers.last(), Some(&("tools".to_owned(), 2, true)));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_task_that_needs_what_is_not_there_says_so() {
    let world = world(&[
        &format!("{REPORT}, secrets: {{KEY: {{keychain: api}}}}}}"),
        "{name: vm, run: 'true', isolation: strict, runtime: tart}",
        "{name: big, run: 'true', isolation: shared, runtime: docker, image: '-x'}",
        "{name: plain, run: 'true', isolation: shared, runtime: docker}",
    ]);
    let daemon = world.start().await;
    let failure = async |name: &str| {
        run(&daemon.client, name).await;
        let run = newest(&daemon, name, TaskRunRecordStatus::Failed).await;
        run.reason.unwrap().message
    };
    assert!(failure("report").await.contains("`kinhin task set-secret ITEM`"));
    assert!(failure("big").await.contains("image '-x' is not an image reference"));
    *world.outside.programs.lock().unwrap() = kinhin_daemon::Programs::default();
    assert!(failure("plain").await.contains("Docker is not installed"));
    let list: TaskListReply = ask(&daemon.client, RpcMethod::TaskList).await;
    let vm = &list.tasks[1];
    assert_eq!(vm.place, TaskListReplyTaskPlace::Unavailable);
    let why = vm.place_problem.clone().unwrap();
    // The whole reason, whatever the system, and the same when someone tries. That is no failed run.
    assert!(why.contains("Tart VMs"), "{why}");
    assert_eq!(refusal(&daemon.client, RpcMethod::TaskRun, &named("vm")).await, why);
    assert_eq!(detail(&daemon.client, "vm").await.runs, []);
    assert_eq!(list.failed, 3);

    let unknown = "no task named 'x' (tasks: in the config)";
    assert_eq!(refusal(&daemon.client, RpcMethod::TaskRun, &named("x")).await, unknown);
    assert_eq!(
        refusal(&daemon.client, RpcMethod::TaskDetail, &named("x")).await,
        unknown
    );
    for id in ["", "../../config"] {
        let why = refusal(&daemon.client, RpcMethod::TaskLog, &with_id(id)).await;
        assert_eq!(why, format!("no run matches '{id}'"));
    }
    daemon.end().await.unwrap();
}

/// The fleet does not run on this machine either, but the tasks are read without it.
#[tokio::test]
async fn a_task_does_not_run_in_a_windows_container() {
    let world = world(&[]);
    let config = with(&[&format!("{REPORT}}}")]);
    world.configure(&config.replace("image: runner", "image: runner, platform: windows/amd64"));
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    let run = newest(&daemon, "report", TaskRunRecordStatus::Failed).await;
    let why = run.reason.unwrap().message;
    assert!(why.contains("Tasks run in Linux containers"), "{why}");
    daemon.end().await.unwrap();
}

/// The programs that it needs are never there, as the ones that this daemon runs only pretend.
#[tokio::test]
async fn a_task_never_runs_without_its_sandbox() {
    let mut world = world(&["{name: closed, run: 'true', isolation: shared, runtime: sandboxed}"]);
    let empty = world.folder.path().to_str().unwrap().to_owned();
    world.environment.push(("PATH", empty));
    world.environment.push(("LANG", "C.UTF-8".to_owned()));
    let daemon = world.start().await;
    let has_sandbox = kinhin_core::host::OS != kinhin_domain::HostOs::Windows;
    let list: TaskListReply = ask(&daemon.client, RpcMethod::TaskList).await;
    let is_placed = list.tasks[0].place == TaskListReplyTaskPlace::SandboxYou;
    assert_eq!(is_placed, has_sandbox);
    if is_placed {
        run(&daemon.client, "closed").await;
        let run = newest(&daemon, "closed", TaskRunRecordStatus::Failed).await;
        assert_eq!(run.exit_code, None);
        let why = run.reason.unwrap().message;
        // A Mac also says whether an administrator allows it.
        assert!(why.contains("so nothing was run"), "{why}");
    } else {
        let why = refusal(&daemon.client, RpcMethod::TaskRun, &named("closed")).await;
        assert!(
            why.contains("the sandbox (runtime: sandboxed) is not supported"),
            "{why}"
        );
    }
    let calls = world.outside.task_commands.calls().concat();
    assert!(!calls.iter().any(|argument| argument.contains("srt.json")));
    daemon.end().await.unwrap();
}

/// A machine without room, and a config that broke since the task was started.
#[tokio::test]
async fn a_task_that_does_not_fit_is_not_started() {
    let world = world(&[&format!("{REPORT}}}")]);
    world.configure(&with(&[&format!("{REPORT}}}")]).replace("image: runner", "image: runner, cpus: 65"));
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    let run = newest(&daemon, "report", TaskRunRecordStatus::Failed).await;
    let why = run.reason.unwrap().message;
    assert!(
        why.contains("no room for the task's instance: cpu (need 65 cores per instance"),
        "{why}"
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn runs_are_counted_and_cancelled() {
    let world = world(&[&format!("{REPORT}}}")]);
    world.outside.task_commands.on("-ls", [Reply::says(""), Reply::Hangs]);
    let daemon = world.start().await;
    assert_eq!(daemon.status().await.running_tasks, Some(0));
    run(&daemon.client, "report").await;
    let going = newest(&daemon, "report", TaskRunRecordStatus::Running).await;
    assert_eq!(daemon.status().await.running_tasks, Some(1));
    assert_eq!(detail(&daemon.client, "report").await.summary.running, 1);
    let again = refusal(&daemon.client, RpcMethod::TaskRun, &named("report")).await;
    assert_eq!(again, "task 'report' is already running (concurrency: forbid)");
    let cancelled = daemon
        .client
        .command_with(RpcMethod::TaskCancel, &with_id(&going.id))
        .await;
    cancelled.unwrap();
    newest(&daemon, "report", TaskRunRecordStatus::Cancelled).await;
    until("nothing runs", async || daemon.status().await.running_tasks == Some(0)).await;
    let why = refusal(&daemon.client, RpcMethod::TaskCancel, &with_id(&going.id)).await;
    assert_eq!(why, format!("no run '{}' is going in the daemon", going.id));

    // `kinhin restart --force` cancels them all, and only goes on when they are over.
    run(&daemon.client, "report").await;
    newest(&daemon, "report", TaskRunRecordStatus::Running).await;
    daemon.client.command(RpcMethod::CancelTasks, None).await.unwrap();
    assert_eq!(daemon.status().await.running_tasks, Some(0));
    assert_eq!(world.outside.task_runtime.existing_instance_ids().await.unwrap(), []);
    daemon.end().await.unwrap();
}

/// Swift counts it as one that runs, and nothing says why its log stays empty.
#[tokio::test]
async fn a_run_that_waits_for_room_says_so() {
    let world = world(&[&format!("{REPORT}}}")]);
    let names: Vec<_> = (1..100).map(|number| format!("kinhin-{number}")).collect();
    world.outside.task_commands.on("ps", [Reply::says(names.join("\n"))]);
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    until("it waits", async || {
        let runs = detail(&daemon.client, "report").await.runs;
        runs.first().is_some_and(|run| run.waiting_for.is_some())
    })
    .await;
    let tasks = ask::<TaskListReply>(&daemon.client, RpcMethod::TaskList).await.tasks;
    let [shown] = &tasks[..] else { panic!("one task") };
    // An older client goes on to see a run.
    assert_eq!((shown.running, shown.waiting), (1, Some(1)));
    let last = shown.last_run.clone().unwrap();
    assert_eq!(last.status, TaskRunRecordStatus::Running);
    let why = last.waiting_for.unwrap();
    assert!(
        why.starts_with("99 instances are running or about to and this "),
        "{why}"
    );
    let run = with_id(&last.id);
    daemon.client.command_with(RpcMethod::TaskCancel, &run).await.unwrap();
    let over = newest(&daemon, "report", TaskRunRecordStatus::Cancelled).await;
    assert_eq!(over.waiting_for, None);
    let shown = detail(&daemon.client, "report").await.summary;
    assert_eq!((shown.running, shown.waiting), (0, Some(0)));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_run_ends_with_the_daemon() {
    let world = world(&[&format!("{REPORT}}}")]);
    world.outside.task_commands.on("-ls", [Reply::says(""), Reply::Hangs]);
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    let run = newest(&daemon, "report", TaskRunRecordStatus::Running).await;
    let log = daemon.log.clone();
    daemon.end().await.unwrap();
    let record = store(&world, &log).run("report", Some(&run.id)).unwrap();
    assert_eq!(record.status, RunStatus::Cancelled);
}

/// A container that does not go must not keep the process. Its record is there for the next daemon.
#[tokio::test]
async fn a_task_that_does_not_end_is_left_behind() {
    let world = world(&[&format!("{REPORT}}}")]);
    world.outside.task_commands.on("-ls", [Reply::says(""), Reply::Hangs]);
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    newest(&daemon, "report", TaskRunRecordStatus::Running).await;
    let mut parked = world
        .outside
        .task_runtime
        .control()
        .park_next(RuntimeOperation::Teardown);
    let log = daemon.log.clone();
    let ending = daemon.ask_to_end();
    parked.reached().await;
    // The log is written on a thread of its own, and time never jumps while such a thread runs.
    pause();
    while !ending.is_finished() {
        advance(Duration::from_millis(100)).await;
    }
    ending.await.unwrap().unwrap();
    let left = "a task did not end in time";
    assert!(log.recent(20).iter().any(|entry| entry.message.starts_with(left)));
    parked.release();
}

/// A drain ahead of a restart leaves what is asked for to the next daemon.
#[tokio::test]
async fn nothing_starts_during_a_drain() {
    let world = world(&[&format!("{REPORT}}}")]);
    let daemon = world.start().await;
    for lift in [RpcMethod::Undrain, RpcMethod::Resume] {
        daemon.client.command(RpcMethod::Drain, None).await.unwrap();
        run(&daemon.client, "report").await;
        let before = detail(&daemon.client, "report").await.runs.len();
        assert_eq!(daemon.status().await.running_tasks, Some(0));
        daemon.client.command(lift, None).await.unwrap();
        until("it runs", async || {
            detail(&daemon.client, "report").await.runs.len() > before
        })
        .await;
        newest(&daemon, "report", TaskRunRecordStatus::Succeeded).await;
        // The result is there a moment before the task can run again.
        until("it has ended", async || daemon.status().await.running_tasks == Some(0)).await;
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_list_shows_the_tasks_and_the_last_day() {
    let world = world(&[
        "{name: nightly, run: 'curl -H \"Authorization: Bearer ghp_0123456789abcdefghijABCDEFGHIJ012345\"', isolation: \
         none, schedule: {cron: '0 3 * * *', timezone: Europe/Amsterdam}, env: {A: b}}",
        &format!("{REPORT}, schedule: {{every: 6h}}, secrets: {{KEY: {{keychain: api, env: false}}}}}}"),
        "{name: by-hand, run: 'true', isolation: none}",
    ]);
    let now: Timestamp = SystemTime::now().into();
    let ago = |hours: f64| Timestamp::from_unix_seconds(now.unix_seconds() - hours * 3600.0).unwrap();
    let store = store(&world, &world.workshop().0.log);
    for (id, status, trigger, hours) in [
        ("00000001", RunStatus::Succeeded, RunTrigger::Schedule, 30.0),
        ("00000002", RunStatus::Missed, RunTrigger::Schedule, 5.0),
        ("00000003", RunStatus::Succeeded, RunTrigger::CatchUp, 4.0),
        ("00000004", RunStatus::TimedOut, RunTrigger::Schedule, 1.0),
    ] {
        let record = RunRecord {
            id: id.to_owned(),
            task: "report".to_owned(),
            trigger,
            scheduled_for: None,
            started_at: ago(hours).into(),
            ended_at: None,
            status,
            attempts: 1,
            exit_code: None,
            reason: Some(RunReason::Cancelled {}),
            waiting_for: Some("room".to_owned()),
            artifacts: vec!["out/a.txt".to_owned(), "gone".to_owned()],
        };
        store.record(&record).unwrap();
    }
    let kept = store.artifacts("report", "00000004").join("out");
    fs::create_dir_all(&kept).unwrap();
    fs::write(kept.join("a.txt"), "12345").unwrap();
    let text: Vec<_> = (0..501).map(|line| format!("line {line}")).collect();
    store.write_log("00000004", &text.join("\n")).unwrap();

    let daemon = world.start().await;
    let list = async || ask::<TaskListReply>(&daemon.client, RpcMethod::TaskList).await;
    let next = async |task: usize| list().await.tasks[task].next_run;
    until("the next runs are planned", async || {
        next(0).await.is_some() && next(1).await.is_some()
    })
    .await;
    let shown = list().await;
    assert_eq!((shown.succeeded, shown.failed, shown.missed), (1, 1, 1));
    assert_eq!(shown.missed_run.unwrap().id, "00000003");
    assert!(shown.time_zones.contains(&"Europe/Amsterdam".to_owned()));
    let [nightly, report, by_hand] = &shown.tasks[..] else {
        panic!("three tasks")
    };
    assert!(nightly.task.masked && !nightly.task.run.contains("ghp_"));
    let schedule = serde_json::to_value(&nightly.task.schedule).unwrap();
    assert_eq!(schedule, json!({"cron": "0 3 * * *", "timeZone": "Europe/Amsterdam"}));
    let schedule = serde_json::to_value(&report.task.schedule).unwrap();
    assert_eq!(schedule, json!({"everySeconds": 21_600}));
    assert!(!report.task.masked && report.task.secrets["KEY"].item == "api");
    assert_eq!(
        (report.task.runtime.as_deref(), report.task.timeout_seconds),
        (Some("docker"), 3_600)
    );
    assert!(by_hand.next_run.is_none() && by_hand.last_run.is_none());
    let newest = report.last_run.as_ref().unwrap();
    let sizes: Vec<_> = newest.artifacts.iter().map(|artifact| artifact.bytes).collect();
    assert_eq!((newest.id.as_str(), sizes), ("00000004", vec![Some(5), None]));
    let log = daemon
        .client
        .command_with(RpcMethod::TaskLog, &with_id("00000004"))
        .await
        .unwrap();
    let log: TaskLogReply = read(log);
    assert_eq!(
        (log.lines.len(), log.lines[0].as_str(), log.truncated),
        (500, "line 1", true)
    );

    let enable = |name: &str, enabled| TaskEnabledRequest {
        name: name.to_owned(),
        enabled,
    };
    let off = daemon
        .client
        .command_with(RpcMethod::TaskSetEnabled, &enable("report", false))
        .await;
    off.unwrap();
    let shown = list().await;
    assert!(!shown.tasks[1].enabled && shown.tasks[1].next_run.is_none());
    let why = refusal(&daemon.client, RpcMethod::TaskSetEnabled, &enable("x", true)).await;
    assert_eq!(why, "no task named 'x' (tasks: in the config)");
    let file = world.paths().state().join("tasks").join("disabled.json");
    world
        .os
        .fail_for(&file, Call::Rename, 1, std::io::ErrorKind::PermissionDenied);
    let why = refusal(&daemon.client, RpcMethod::TaskSetEnabled, &enable("report", true)).await;
    assert!(why.starts_with("could not write disabled.json"), "{why}");
    daemon.end().await.unwrap();
}

/// A change needs no reload, and one that breaks the config stops no task. An engine is not made anew for one either.
#[tokio::test]
async fn the_config_is_read_again_when_it_changes() {
    let world = World::empty();
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/bin/docker"));
    let daemon = world.start().await;
    let client = &daemon.client;
    let list = async || ask::<TaskListReply>(client, RpcMethod::TaskList).await.tasks.len();
    let why = client.command(RpcMethod::TaskList, None).await.unwrap_err();
    assert!(why.to_string().contains("config not found"), "{why}");
    let why = refusal(client, RpcMethod::TaskDetail, &named("report")).await;
    assert!(why.contains("config not found"), "{why}");
    let why = refusal(client, RpcMethod::TaskLog, &with_id("00000001")).await;
    assert!(why.contains("config not found"), "{why}");
    let why = refusal(client, RpcMethod::TaskRun, &named("report")).await;
    assert!(why.contains("config not found"), "{why}");
    let enable = TaskEnabledRequest {
        name: "report".to_owned(),
        enabled: true,
    };
    let why = refusal(client, RpcMethod::TaskSetEnabled, &enable).await;
    assert!(why.contains("config not found"), "{why}");
    world.configure(&with(&[&format!("{REPORT}}}")]));
    assert_eq!(list().await, 1);
    client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    run(client, "report").await;
    newest(&daemon, "report", TaskRunRecordStatus::Succeeded).await;
    world.configure("tasks: 3");
    assert_eq!(list().await, 1);
    run(client, "report").await;
    let run = newest(&daemon, "report", TaskRunRecordStatus::Failed).await;
    assert!(run.reason.unwrap().message.starts_with("could not read the config: "));
    let other = "{name: other, run: 'true', isolation: none}";
    world.configure(&with(&[&format!("{REPORT}}}"), other]));
    client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    assert_eq!(list().await, 2);
    assert!(!daemon.logged("engine rebuilt"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_webhooks_hear_of_a_task_that_fails() {
    let hook = "alerts: {enabled: true, webhooks: [{name: ops, url: 'https://hooks.example.com/x'}]}\n";
    let world = world(&[]);
    world.configure(&format!("{}{hook}", with(&[&format!("{REPORT}}}")])));
    world
        .outside
        .task_commands
        .on("-ls", [Reply::says(""), Reply::fails(2, "no rule")]);
    let daemon = world.start().await;
    run(&daemon.client, "report").await;
    until("the webhook hears it", async || {
        let told = world.outside.told.lock().unwrap();
        told.iter().any(|line| line.starts_with("ops task:report Firing"))
    })
    .await;
    daemon.end().await.unwrap();
}

/// The store of the tokens does not open, which is not the same as nothing being stored.
#[tokio::test]
async fn a_secret_that_cannot_be_read_is_a_problem() {
    let mut world = world(&[&format!("{REPORT}, secrets: {{KEY: {{keychain: api}}}}}}")]);
    world.environment.retain(|(name, _)| *name != "KINHIN_TOKEN_STORE");
    // A debug build never opens the Keychain, on a Mac either.
    world.platform = kinhin_core::paths::Platform::MacOs;
    let daemon = world.start().await;
    let shown = detail(&daemon.client, "report").await;
    assert_eq!(shown.stored_secrets, [""; 0]);
    assert!(shown.secrets_problem.is_some());
    daemon.end().await.unwrap();
}

/// The real Docker and shell of this machine, as far as they are asked nothing.
#[tokio::test]
async fn the_containers_of_tasks_are_no_runners() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let commands = Arc::new(FakeRunner::new());
    let machine = crate::machine::this_machine(&world, &workshop, commands);
    let config = workshop.config().unwrap();
    let docker = config.docker.as_ref().unwrap();
    let runtime = kinhin_daemon::Outside::task_runtime(&machine, docker, true);
    assert_eq!(runtime.id(), RuntimeId::Docker);
    let nobody = kinhin_core::command::Command::new("kinhin-no-such-program", [""; 0]);
    let cancel = tokio_util::sync::CancellationToken::new();
    let ran = kinhin_daemon::Outside::task_commands(&machine)
        .run(&nobody, &cancel)
        .await;
    assert!(ran.is_err());
}

/// The client would write it down with the next change, and the task would no longer go with the machine.
#[tokio::test]
async fn a_time_zone_that_the_file_does_not_name_is_left_out() {
    let world = world(&["{name: t, run: 'true', isolation: none, schedule: {cron: '0 4 * * *'}}"]);
    let daemon = world.start().await;
    let list: TaskListReply = ask(&daemon.client, RpcMethod::TaskList).await;
    let schedule = serde_json::to_value(&list.tasks[0].task.schedule).unwrap();
    assert_eq!(schedule, json!({"cron": "0 4 * * *"}));
    daemon.end().await.unwrap();
}
