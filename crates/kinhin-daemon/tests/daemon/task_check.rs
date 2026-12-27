//! `task_analyze`, `task_check` and `task_check_report`. What they find has its tests in `kinhin-features`.

use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

use kinhin_core::redact::MASK;
use kinhin_daemon::Client;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    ConfiguredTask, ConfiguredTaskSecret, RpcMethod, TaskAnalyzeReply, TaskAnalyzeReplyWarningKind, TaskAnalyzeRequest,
    TaskCheckReply, TaskCheckReportReply, TaskCheckRequest, TaskCheckResult, TaskCheckResultToolState, TaskListReply,
    TaskRunIdRequest, TaskRunRecordReasonKind, TaskRunRecordStatus, TaskSecretValue,
};
use kinhin_testkit::command::Reply;
use serde_json::json;

use crate::calls::refusal;
use crate::task_edit::task;
use crate::world::{CONFIG, World, ask, read, until};

/// A daemon with a Docker that prints `replies` for a task.
fn world(replies: impl IntoIterator<Item = Reply>) -> World {
    let world = World::new();
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/bin/docker"));
    let replies = [Reply::says("")].into_iter().chain(replies);
    world.outside.task_commands.on("-ls", replies.collect::<Vec<_>>());
    world
}

/// What `found` warns of. Its texts say the same to a client that does not know the kinds.
fn kinds(found: &TaskAnalyzeReply) -> Vec<TaskAnalyzeReplyWarningKind> {
    let reasons = found.warning_reasons.as_deref().unwrap();
    let texts: Vec<_> = reasons.iter().map(|reason| reason.message.clone()).collect();
    assert_eq!(texts, found.warnings);
    reasons.iter().map(|reason| reason.kind.clone()).collect()
}

async fn analyze(client: &Client, path: &str) -> TaskAnalyzeReply {
    let asked = TaskAnalyzeRequest { path: path.to_owned() };
    read(client.command_with(RpcMethod::TaskAnalyze, &asked).await.unwrap())
}

fn check(task: ConfiguredTask) -> TaskCheckRequest {
    TaskCheckRequest {
        replaces: None,
        secret_values: None,
        task,
    }
}

async fn start(client: &Client, asked: &TaskCheckRequest) -> TaskRunIdRequest {
    let reply = client.command_with(RpcMethod::TaskCheck, asked).await.unwrap();
    let TaskCheckReply { id } = read(reply);
    TaskRunIdRequest { id }
}

async fn report(client: &Client, id: &TaskRunIdRequest) -> Option<TaskCheckResult> {
    let reply = client.command_with(RpcMethod::TaskCheckReport, id).await.unwrap();
    read::<TaskCheckReportReply>(reply).report
}

async fn done(client: &Client, id: &TaskRunIdRequest) -> TaskCheckResult {
    until("the check is over", async || report(client, id).await.is_some()).await;
    report(client, id).await.unwrap()
}

#[tokio::test]
async fn a_folder_becomes_a_task_that_a_client_can_save() {
    let world = World::new();
    fs::create_dir(world.file("web")).unwrap();
    world.write("web/package.json", "{}");
    let daemon = world.start().await;
    let found = analyze(&daemon.client, world.file("web").to_str().unwrap()).await;
    assert_eq!(
        (found.task.name.as_str(), found.task.isolation.as_str()),
        ("web", "none")
    );
    assert!(found.task.run.ends_with("npm test"), "{}", found.task.run);
    assert!(!found.task.masked && found.warnings.len() == 1, "{found:?}");
    assert_eq!(kinds(&found), [TaskAnalyzeReplyWarningKind::NoRemote]);
    let asked = json!({"task": found.task});
    daemon.client.command_with(RpcMethod::TaskSave, &asked).await.unwrap();
    let list: TaskListReply = ask(&daemon.client, RpcMethod::TaskList).await;
    assert_eq!(list.tasks.first().map(|it| it.task.run.clone()), Some(found.task.run));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_credential_in_a_script_is_not_shown() {
    let world = World::new();
    let token = format!("ghp_{}", "a1B2".repeat(9));
    world.write(
        "up.sh",
        format!("npm ci\ncurl -H 'Authorization: Bearer {token}' https://a.example\n"),
    );
    let daemon = world.start().await;
    // Nobody knows then what the image has.
    world.configure("version: 1\nnonsense: true\n");
    let found = analyze(&daemon.client, world.file("up.sh").to_str().unwrap()).await;
    assert!(found.task.masked && found.task.run.contains(MASK), "{}", found.task.run);
    assert!(!format!("{found:?}").contains(&token));
    let warns = |text: &str| found.warnings.iter().any(|warning| warning.contains(text));
    assert!(
        warns("could not read config.yaml") && warns("which is hidden here"),
        "{:?}",
        found.warnings
    );
    let expected = [
        TaskAnalyzeReplyWarningKind::ConfigUnreadable,
        TaskAnalyzeReplyWarningKind::HiddenCredential,
    ];
    assert_eq!(kinds(&found), expected);
    let tools: Vec<_> = found
        .tools
        .iter()
        .map(|tool| (tool.command.as_str(), tool.called_as.as_deref()))
        .collect();
    assert_eq!(tools.first(), Some(&("npm", Some("npm"))));

    // The mask would run instead of what it stands for.
    let why = refusal(&daemon.client, RpcMethod::TaskCheck, &check(found.task)).await;
    assert!(why.contains("stands for a secret that was cut out"), "{why}");
    let missing = world.file("nothing").to_str().unwrap().to_owned();
    for (path, expected) in [
        ("up.sh".to_owned(), "'up.sh' is not an absolute path"),
        (missing, "no file or folder"),
    ] {
        let why = refusal(&daemon.client, RpcMethod::TaskAnalyze, &TaskAnalyzeRequest { path }).await;
        assert!(why.contains(expected), "{why}");
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_task_is_checked_before_it_is_saved() {
    let printed = "KINHIN_CHECK tool=make state=found version=GNU Make 4\nKINHIN_CHECK tool=go state=missing\n\
                   KINHIN_CHECK run=started\nmade it\n";
    let world = world([Reply::says(printed), Reply::Hangs]);
    let daemon = world.start().await;
    let client = &daemon.client;
    let secret = ConfiguredTaskSecret {
        env: false,
        item: "api".to_owned(),
    };
    let new = ConfiguredTask {
        run: "make\ngo test\njq".to_owned(),
        secrets: BTreeMap::from([("KEY".to_owned(), secret)]),
        ..task("new")
    };
    let typed = TaskSecretValue {
        item: "api".to_owned(),
        secret: SecretText::new("typed-and-not-saved".to_owned()),
    };
    let asked = TaskCheckRequest {
        secret_values: Some(vec![typed]),
        ..check(new.clone())
    };
    let id = start(client, &asked).await;
    let found = done(client, &id).await;
    let tools: Vec<_> = found
        .tools
        .iter()
        .map(|tool| (tool.command.as_str(), tool.state.as_str()))
        .collect();
    assert_eq!(tools, [("make", "found"), ("go", "missing"), ("jq", "unchecked")]);
    assert_eq!(
        found.tools.first().and_then(|tool| tool.version.as_deref()),
        Some("GNU Make 4")
    );
    assert_eq!(
        found.tools.last().map(|tool| &tool.state),
        Some(&TaskCheckResultToolState::Unchecked)
    );
    assert_eq!(found.log_tail.last().map(String::as_str), Some("made it"));
    assert_eq!(found.summary, "missing go, 1 tool not probed · the run succeeded");
    assert_eq!(
        (found.passed, found.exit_code, found.run_reason),
        (false, Some(0), None)
    );
    let list: TaskListReply = ask(client, RpcMethod::TaskList).await;
    assert!(list.tasks.is_empty());

    // Without the value it does not start: it was not stored.
    let found = done(client, &start(client, &check(new)).await).await;
    assert_eq!(found.run_status, TaskRunRecordStatus::Failed);
    let kind = found.run_reason.map(|reason| reason.kind);
    assert_eq!(kind, Some(TaskRunRecordReasonKind::Failed));

    let id = start(client, &check(task("long"))).await;
    assert_eq!(report(client, &id).await, None);
    assert_eq!(daemon.status().await.running_tasks, Some(1));
    client.command_with(RpcMethod::TaskCancel, &id).await.unwrap();
    assert_eq!(done(client, &id).await.run_status, TaskRunRecordStatus::Cancelled);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_saved_task_is_checked_with_what_was_hidden() {
    let world = world([Reply::says("")]);
    let token = format!("ghp_{}", "a1B2".repeat(9));
    let entry = format!("{{name: old, run: 'make {token}', isolation: shared, runtime: docker}}");
    world.configure(&format!("{CONFIG}tasks: [{entry}]\n"));
    let daemon = world.start().await;
    let client = &daemon.client;
    let list: TaskListReply = ask(client, RpcMethod::TaskList).await;
    let shown = list.tasks.first().unwrap().task.clone();
    assert!(shown.masked);
    let asked = |replaces: &str| TaskCheckRequest {
        replaces: Some(replaces.to_owned()),
        ..check(shown.clone())
    };
    let found = done(client, &start(client, &asked("old")).await).await;
    assert_eq!(found.run_status, TaskRunRecordStatus::Succeeded);
    let why = refusal(client, RpcMethod::TaskCheck, &asked("nobody")).await;
    assert_eq!(why, "no task named 'nobody' (tasks: in the config)");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_check_that_cannot_start_is_refused() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let nowhere = ConfiguredTask {
        isolation: "strict".to_owned(),
        runtime: Some("tart".to_owned()),
        ..task("vm")
    };
    let nameless = task("");
    let stray = TaskCheckRequest {
        secret_values: Some(vec![TaskSecretValue {
            item: "other".to_owned(),
            secret: SecretText::new("x".to_owned()),
        }]),
        ..check(task("a"))
    };
    for (asked, expected) in [
        (check(nowhere), "so the task was not run"),
        (check(nameless), "name must be letters"),
        (stray, "the task has no secret 'other'"),
    ] {
        let why = refusal(client, RpcMethod::TaskCheck, &asked).await;
        assert!(why.contains(expected), "{why}");
    }
    let id = TaskRunIdRequest { id: "0".to_owned() };
    let why = refusal(client, RpcMethod::TaskCheckReport, &id).await;
    assert!(why.starts_with("there is no report of a check '0'"), "{why}");
    client.command(RpcMethod::Drain, None).await.unwrap();
    let why = refusal(client, RpcMethod::TaskCheck, &check(task("a"))).await;
    assert_eq!(why, "kinhin is stopping");
    daemon.end().await.unwrap();
}
