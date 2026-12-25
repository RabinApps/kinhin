//! `task_save` and `task_preview`. How a task is written has its tests in `kinhin-config`.

use std::collections::BTreeMap;
use std::fs;
use std::io::ErrorKind;

use kinhin_core::paths::Platform;
use kinhin_core::redact::MASK;
use kinhin_daemon::Client;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    ConfiguredTask, ConfiguredTaskSchedule, ConfiguredTaskSecret, RpcMethod, TaskEnabledRequest, TaskListReply,
    TaskPreviewReply, TaskPreviewRequest, TaskSaveRequest, TaskSecretValue,
};
use kinhin_testkit::os::Call;
use serde_json::json;

use crate::calls::refusal;
use crate::world::{CONFIG, World, ask, read};

const SECRET: &str = "a-value-that-nobody-sees";

/// A task as the app sends one: every field, with the defaults.
pub fn task(name: &str) -> ConfiguredTask {
    ConfiguredTask {
        allow_read: Vec::new(),
        artifacts: Vec::new(),
        concurrency: "forbid".to_owned(),
        env: BTreeMap::new(),
        image: None,
        inspect_tls: false,
        isolation: "shared".to_owned(),
        masked: false,
        missed: "skip".to_owned(),
        name: name.to_owned(),
        network: Vec::new(),
        notify: true,
        profile: "generic".to_owned(),
        retries: 0,
        run: "make".to_owned(),
        runtime: Some("docker".to_owned()),
        schedule: None,
        secrets: BTreeMap::new(),
        timeout_seconds: 3600,
    }
}

fn save(task: ConfiguredTask, replaces: Option<&str>) -> TaskSaveRequest {
    TaskSaveRequest {
        replaces: replaces.map(str::to_owned),
        revision: None,
        secret_values: None,
        task,
    }
}

/// A task with a secret of the store, whose new value comes too.
fn with_secret(name: &str, item: &str, value: &str) -> TaskSaveRequest {
    let secret = ConfiguredTaskSecret {
        env: false,
        item: "api".to_owned(),
    };
    let task = ConfiguredTask {
        secrets: BTreeMap::from([("KEY".to_owned(), secret)]),
        ..task(name)
    };
    TaskSaveRequest {
        secret_values: Some(vec![TaskSecretValue {
            item: item.to_owned(),
            secret: SecretText::new(value.to_owned()),
        }]),
        ..save(task, None)
    }
}

async fn list(client: &Client) -> TaskListReply {
    ask(client, RpcMethod::TaskList).await
}

/// The names of the tasks, with a mark at those that are switched off.
async fn names(client: &Client) -> Vec<String> {
    let tasks = list(client).await.tasks.into_iter();
    tasks
        .map(|it| format!("{}{}", it.task.name, if it.enabled { "" } else { " off" }))
        .collect()
}

async fn preview(client: &Client, task: ConfiguredTask, replaces: Option<&str>) -> TaskPreviewReply {
    let replaces = replaces.map(str::to_owned);
    let asked = TaskPreviewRequest { replaces, task };
    read(client.command_with(RpcMethod::TaskPreview, &asked).await.unwrap())
}

fn on_disk(world: &World) -> String {
    fs::read_to_string(world.file("config.yaml")).unwrap()
}

#[tokio::test]
async fn a_task_is_added_and_changed_without_a_reload() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    client
        .command_with(RpcMethod::TaskSave, &save(task("report"), None))
        .await
        .unwrap();
    assert!(on_disk(&world).starts_with(CONFIG), "{}", on_disk(&world));
    assert_eq!(names(client).await, ["report"]);

    let twice = refusal(client, RpcMethod::TaskSave, &save(task("report"), None)).await;
    assert_eq!(twice, "a task named 'report' already exists");
    let nobody = refusal(client, RpcMethod::TaskSave, &save(task("report"), Some("x"))).await;
    assert_eq!(nobody, "no task named 'x' in config.yaml");

    // What was switched off stays off under its new name, and the old name is free again.
    let off = TaskEnabledRequest {
        name: "report".to_owned(),
        enabled: false,
    };
    client.command_with(RpcMethod::TaskSetEnabled, &off).await.unwrap();
    let renamed = save(task("weekly"), Some("report"));
    client.command_with(RpcMethod::TaskSave, &renamed).await.unwrap();
    assert_eq!(names(client).await, ["weekly off"]);
    client
        .command_with(RpcMethod::TaskSave, &save(task("report"), None))
        .await
        .unwrap();
    assert_eq!(names(client).await, ["weekly off", "report"]);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn what_cannot_be_saved_changes_nothing() {
    let world = World::new();
    world.configure(&format!("{CONFIG}tasks: [{{name: old, run: x}}]\n"));
    let daemon = world.start().await;
    let client = &daemon.client;
    let before = on_disk(&world);
    // The name that the new task would have is switched before the file is written.
    let switched_off = world.paths().state().join("tasks").join("disabled.json");
    let file = world.file("config.yaml");
    for (refused, expected) in [
        (&switched_off, "could not write disabled.json"),
        (&file, "config could not be written"),
    ] {
        world.os.fail_for(refused, Call::Rename, 1, ErrorKind::PermissionDenied);
        let why = refusal(client, RpcMethod::TaskSave, &save(task("new"), Some("old"))).await;
        assert!(why.starts_with(expected), "{why}");
        assert_eq!(on_disk(&world), before);
    }
    for (asked, expected) in [
        (with_secret("a", "other", SECRET), "the task has no secret 'other'"),
        (with_secret("a", "api", " \n"), "no value given for the secret 'api'"),
    ] {
        let why = refusal(client, RpcMethod::TaskSave, &asked).await;
        assert!(why.starts_with(expected), "{why}");
    }
    world.os.fail_for(&file, Call::Rename, 1, ErrorKind::PermissionDenied);
    let why = refusal(client, RpcMethod::TaskSave, &save(task("a"), None)).await;
    assert!(why.starts_with("config could not be written"), "{why}");
    assert_eq!(on_disk(&world), before);

    fs::write(world.file("config.yaml"), "nope: 1\n").unwrap();
    let why = refusal(client, RpcMethod::TaskSave, &save(task("new"), Some("old"))).await;
    assert!(why.contains("unknown key 'nope'"), "{why}");
    fs::remove_file(world.file("config.yaml")).unwrap();
    let why = refusal(client, RpcMethod::TaskSave, &save(task("new"), None)).await;
    assert!(why.contains("config not found"), "{why}");
    daemon.end().await.unwrap();
}

/// The environment keeps nothing, so the value would be lost.
#[tokio::test]
async fn a_store_that_keeps_nothing_refuses_the_secret_and_the_task() {
    let world = World::new();
    world.configure(&format!("{CONFIG}tasks: [{{name: old, run: x}}]\n"));
    let daemon = world.start().await;
    let client = &daemon.client;
    let before = on_disk(&world);
    let mut asked = with_secret("new", "api", SECRET);
    asked.replaces = Some("old".to_owned());
    let why = refusal(client, RpcMethod::TaskSave, &asked).await;
    assert!(why.contains("KINHIN_TOKEN_STORE=env"), "{why}");
    assert_eq!(on_disk(&world), before);
    assert!(!world.paths().state().join("tasks/disabled.json").exists());
    // Without a value there is nothing to keep.
    asked.secret_values = None;
    client.command_with(RpcMethod::TaskSave, &asked).await.unwrap();
    assert!(on_disk(&world).contains("KEY: \"api\""), "{}", on_disk(&world));
    daemon.end().await.unwrap();
    assert!(!on_disk(&world).contains(SECRET) && !world.log_file().contains(SECRET));
}

#[cfg(target_os = "linux")]
#[tokio::test]
async fn a_secret_goes_in_and_never_comes_back() {
    let mut world = World::new();
    world.environment.clear();
    let daemon = world.start().await;
    let asked = with_secret("report", "api", &format!(" {SECRET}\n"));
    daemon.client.command_with(RpcMethod::TaskSave, &asked).await.unwrap();
    assert!(on_disk(&world).contains("KEY: \"api\""), "{}", on_disk(&world));
    let told = preview(&daemon.client, asked.task, Some("report")).await;
    assert_eq!(told.stored_secrets, ["api"]);
    daemon.end().await.unwrap();
    assert!(!on_disk(&world).contains(SECRET) && !world.log_file().contains(SECRET));
}

/// The tasks of such a file are not in use, so the new one would not show up either.
#[tokio::test]
async fn a_file_that_does_not_load_takes_no_task() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    world.configure(&format!("{CONFIG}nope: 1\n"));
    let before = on_disk(&world);
    let why = refusal(client, RpcMethod::TaskSave, &save(task("new"), None)).await;
    assert!(why.contains("unknown key 'nope'"), "{why}");
    assert_eq!(on_disk(&world), before);
    let told = preview(client, task("new"), None).await;
    assert!(told.problem.unwrap().contains("unknown key 'nope'"));
    assert_eq!(names(client).await, [""; 0]);
    daemon.end().await.unwrap();
}

/// Nobody can look into the store of a Mac here.
#[tokio::test]
async fn a_store_that_does_not_open_stops_the_task_too() {
    let mut world = World::new();
    world.environment.clear();
    world.platform = Platform::MacOs;
    let daemon = world.start().await;
    let asked = with_secret("report", "api", SECRET);
    let why = refusal(&daemon.client, RpcMethod::TaskSave, &asked).await;
    assert!(!why.contains(SECRET), "{why}");
    assert_eq!(on_disk(&world), CONFIG);
    let told = preview(&daemon.client, asked.task, None).await;
    assert!(told.secrets_problem.is_some() && told.problem.is_none(), "{told:?}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_preview_says_what_saving_would_come_to() {
    let mut world = World::new();
    world.environment.push(("KINHIN_TOKEN_TASK_API", SECRET.to_owned()));
    let daemon = world.start().await;
    let client = &daemon.client;
    let mut asked = with_secret("report", "api", SECRET).task;
    let missing = ConfiguredTaskSecret {
        env: false,
        item: "other".to_owned(),
    };
    asked.secrets.insert("MORE".to_owned(), missing);
    asked.schedule = Some(ConfiguredTaskSchedule {
        cron: None,
        every_seconds: Some(3600),
        time_zone: None,
    });
    let told = preview(client, asked.clone(), None).await;
    assert_eq!(
        (told.problem, told.place_problem, told.secrets_problem),
        (None, None, None)
    );
    assert_eq!(told.stored_secrets, ["api"]);
    let times: Vec<_> = told
        .next_runs
        .iter()
        .map(|run| run.timestamp().unix_seconds())
        .collect();
    assert_eq!(times.len(), 3);
    assert!((times[2] - times[0] - 7200.0).abs() < 0.01, "{times:?}");

    asked.timeout_seconds = 0;
    let told = preview(client, asked, None).await;
    let problem = told.problem.unwrap();
    assert!(problem.contains("task.timeout: invalid duration '0s'"), "{problem}");
    assert_eq!((told.next_runs.len(), told.stored_secrets.len()), (0, 1));

    // It could be saved, for another machine.
    let strict = ConfiguredTask {
        isolation: "strict".to_owned(),
        runtime: Some("tart".to_owned()),
        ..task("vm")
    };
    let told = preview(client, strict, None).await;
    assert!(told.problem.is_none() && told.place_problem.is_some(), "{told:?}");
    assert_eq!(on_disk(&world), CONFIG);
    daemon.end().await.unwrap();
}

/// A form sends back what it was shown. What was hidden there is still in the file afterwards.
#[tokio::test]
async fn what_was_hidden_stays_as_it_was() {
    let world = World::new();
    let run = "curl https://me:hunter2secret@example.com/x";
    let env = "PLACE: 'https://me:hunter3secret@example.com/y'";
    world.configure(&format!(
        "{CONFIG}tasks:\n  - name: get\n    run: {run}\n    isolation: shared\n    env: {{{env}}}\n"
    ));
    let daemon = world.start().await;
    let client = &daemon.client;
    let mut shown = list(client).await.tasks.remove(0).task;
    assert!(shown.masked && shown.run.contains(MASK) && !shown.run.contains("hunter2"));
    shown.retries = 3;
    client
        .command_with(RpcMethod::TaskSave, &save(shown.clone(), Some("get")))
        .await
        .unwrap();
    let text = on_disk(&world);
    assert!(
        text.contains(run) && text.contains(env) && text.contains("retries: 3"),
        "{text}"
    );

    // Elsewhere nobody knows what it stands for.
    for change in [
        |task: &mut ConfiguredTask| task.run.push_str(" -v"),
        |task: &mut ConfiguredTask| {
            let value = task.env.remove("PLACE").unwrap();
            task.env.insert("OTHER".to_owned(), value);
        },
    ] {
        let mut asked = shown.clone();
        change(&mut asked);
        let why = refusal(client, RpcMethod::TaskSave, &save(asked, Some("get"))).await;
        assert!(why.contains("cannot be a new value"), "{why}");
    }
    assert_eq!(on_disk(&world), text);
    daemon.end().await.unwrap();
}

/// A form that was open while someone changed the file by hand.
#[tokio::test]
async fn a_change_made_meanwhile_is_not_written_over() {
    let world = World::new();
    world.configure(&format!("{CONFIG}tasks: [{{name: old, run: x, isolation: shared}}]\n"));
    let daemon = world.start().await;
    let client = &daemon.client;
    let revision = async || serde_json::to_value(list(client).await).unwrap()["revision"].clone();
    let seen = revision().await;
    let save = async |name: &str, revision: &serde_json::Value| {
        let asked = json!({"task": task(name), "replaces": "old", "revision": revision});
        client.command_with(RpcMethod::TaskSave, &asked).await
    };
    let by_hand = on_disk(&world).replace("run: x", "run: y");
    world.configure(&by_hand);
    let answer: serde_json::Value = read(save("new", &seen).await.unwrap());
    assert_eq!(answer, json!({"outcome": "conflict"}));
    assert_eq!(on_disk(&world), by_hand);
    assert_eq!(names(client).await, ["old"]);

    let detail = client
        .command_with(RpcMethod::TaskDetail, &json!({"name": "old"}))
        .await;
    let detail: serde_json::Value = read(detail.unwrap());
    let seen = revision().await;
    assert_eq!(detail["revision"], seen);
    let answer: serde_json::Value = read(save("new", &seen).await.unwrap());
    assert_eq!(answer, json!({"outcome": "saved"}));
    assert_eq!(names(client).await, ["new"]);

    // Why the file is of no use matters more than that it changed.
    let seen = revision().await;
    world.configure("nope: 1\n");
    assert_eq!(revision().await, seen, "that of the tasks that are shown");
    let asked = json!({"task": task("more"), "revision": seen});
    let why = refusal(client, RpcMethod::TaskSave, &asked).await;
    assert!(why.contains("unknown key 'nope'"), "{why}");
    daemon.end().await.unwrap();
}
