//! `kinhin task`: `TaskCommandTests`. `e2e/tasks.rs` has runs that start something.

use std::path::PathBuf;

use serde_json::{Value, json};
use tokio::sync::mpsc;

use crate::world::{Script, World};

pub const CONFIG: &str = "\
accounts: [{name: hub, forge: github, scope: acme/api}]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
isolation: shared
";
const SECRET: &str = "a-value-that-nobody-sees";

#[tokio::test]
async fn a_secret_is_stored_from_a_pipe_or_a_prompt() {
    let mut world = World::new();
    world.answers = format!("{SECRET}\n");
    let stored = world.run(&["task", "set-secret", "api", "--token-stdin"]).await;
    assert_eq!(stored.code, 0, "{stored:?}");
    assert!(stored.stdout.starts_with("secret 'api' stored in "), "{stored:?}");
    world.is_interactive = true;
    let stored = world.run(&["task", "secrets", "rotate", "api"]).await;
    assert!(
        stored.stdout.starts_with("Value for 'api' (input hidden)"),
        "{stored:?}"
    );
    assert!(
        !stored.stdout.contains(SECRET) && !stored.stderr.contains(SECRET),
        "{stored:?}"
    );

    let refused = world.run(&["task", "set-secret", "a b", "--token-stdin"]).await;
    assert_eq!(refused.code, 1);
    assert!(refused.stderr.contains("cannot be the name of a secret"), "{refused:?}");
    world.answers = " \n".to_owned();
    let refused = world.run(&["task", "set-secret", "api"]).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (1, "kinhin: no value entered\n")
    );
    world.is_hidden = None;
    let refused = world.run(&["task", "set-secret", "api"]).await;
    assert!(refused.stderr.contains("add --token-stdin"), "{refused:?}");
}

#[tokio::test]
async fn an_interrupt_stores_nothing() {
    let world = World::new();
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = world.run(&["task", "set-secret", "api", "--token-stdin"]).await;
    assert_eq!(ended.code, 130, "{ended:?}");
}

#[tokio::test]
async fn the_items_are_listed_with_their_tasks() {
    let world = World::new();
    let missing = world.run(&["task", "secrets", "list"]).await;
    assert_ne!(missing.code, 0, "{missing:?}");
    world.write("config.yaml", CONFIG);
    let none = world.run(&["task", "secrets", "list"]).await;
    assert_eq!(none.stdout, "no secrets referenced by any task\n", "{none:?}");
    let task = |name: &str, secrets: &str| {
        format!("{{name: {name}, run: x, isolation: shared, runtime: docker, secrets: {{{secrets}}}}}")
    };
    let tasks = [task("b", "A: api, B: other"), task("a", "KEY: api, SAME: api")];
    world.write("config.yaml", &format!("{CONFIG}tasks: [{}]\n", tasks.join(", ")));
    let listed = world.run(&["task", "secrets", "list"]).await;
    assert_eq!(listed.stdout, "item\ttasks\napi\ta, b\nother\tb\n", "{listed:?}");
}

#[tokio::test]
async fn a_check_says_whether_there_is_a_value() {
    let mut world = World::new();
    world.set("KINHIN_TOKEN_TASK_API", SECRET);
    let there = world.run(&["task", "secrets", "check", "api"]).await;
    assert_eq!((there.code, there.stdout.as_str()), (0, "secret 'api': stored\n"));
    let missing = world.run(&["task", "secrets", "check", "other"]).await;
    assert_eq!(
        (missing.code, missing.stdout.as_str()),
        (1, "secret 'other': missing\n")
    );
    let gone = world.run(&["task", "secrets", "delete", "other"]).await;
    assert_eq!((gone.code, gone.stdout.as_str()), (0, "secret 'other' deleted\n"));
    for command in ["check", "delete"] {
        let refused = world.run(&["task", "secrets", command, "a b"]).await;
        assert_eq!(refused.code, 1, "{refused:?}");
    }
}

#[tokio::test]
async fn a_machine_that_is_not_set_up_right_stops_every_command() {
    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    world.answers = SECRET.to_owned();
    for command in [
        &["task", "secrets", "list"][..],
        &["task", "secrets", "check", "api"],
        &["task", "secrets", "delete", "api"],
        &["task", "set-secret", "api", "--token-stdin"],
    ] {
        assert_ne!(world.run(command).await.code, 0, "{command:?}");
    }
    world.is_deaf = true;
    let deaf = world.run(&["task", "set-secret", "api"]).await;
    assert!(deaf.stderr.contains("cannot listen for signals"), "{deaf:?}");
}

/// What the store of the tasks has in a file.
fn stored(world: &World, file: &str) -> PathBuf {
    world.support().join("state").join("tasks").join(file)
}

pub fn with_tasks(tasks: &str) -> World {
    let world = World::new();
    world.write("config.yaml", &format!("{CONFIG}tasks: [{tasks}]\n"));
    world
}

/// One that runs in a container, so that it has a place on every system.
fn shared(name: &str, more: &str) -> String {
    format!("{{name: {name}, run: make, isolation: shared, runtime: docker{more}}}")
}

fn run(id: &str, task: &str, started: &str, status: &str) -> Value {
    json!({
        "id": id, "task": task, "trigger": "manual", "startedAt": started, "endedAt": "2026-06-10T03:01:00Z",
        "status": status, "attempts": 1, "artifacts": [],
    })
}

#[tokio::test]
async fn a_task_is_added_to_the_config() {
    let world = World::new();
    let add = ["task", "add", "nightly", "--run", "make test"];
    let missing = world.run(&add).await;
    assert_eq!((missing.code, missing.stdout.as_str()), (3, ""), "{missing:?}");
    world.write("config.yaml", &format!("# mine\n{CONFIG}"));
    let docker = ["--isolation", "shared", "--runtime", "docker"];
    let added = world.run(&[&add[..], &docker, &["--every", "6h"]].concat()).await;
    assert_eq!(added.stdout, "added task 'nightly' (every 6h)\n", "{added:?}");
    assert_eq!((added.code, added.stderr.as_str()), (0, ""));
    let again = world.run(&add).await;
    assert_eq!(again.code, 3);
    assert!(again.stderr.contains("already exists"), "{again:?}");

    let full = world
        .run(
            &[
                &["task", "add", "full", "--run", "-x", "--runtime", "docker"][..],
                &["--cron", "0 3 * * *", "--timezone", "Europe/London", "--timeout", "10m"],
                &[
                    "--image",
                    "ci",
                    "--retries",
                    "2",
                    "--concurrency",
                    "queue",
                    "--missed",
                    "run-once",
                ],
                &["--env", "A=b=c", "--secret", "FILE=one", "--env-secret", "BOTH=two"],
                &["--artifact", "out/*.xml", "--no-notify", "--json"],
            ]
            .concat(),
        )
        .await;
    let expected = json!({
        "name": "full", "run": "-x", "schedule": {"cron": "0 3 * * *", "timezone": "Europe/London"},
        "runtime": "docker", "image": "ci", "isolation": "strict", "profile": "generic", "timeout": 600, "retries": 2,
        "concurrency": "queue", "missed": "run-once", "env": {"A": "b=c"},
        "secrets": {"FILE": "one", "BOTH": {"keychain": "two", "env": true}}, "network": [], "allowRead": [],
        "inspectTLS": false, "artifacts": ["out/*.xml"], "notify": false,
    });
    // On a Mac or a Windows PC it also says that it cannot run there.
    let full: Value = serde_json::from_str(&full.stdout).unwrap();
    assert_eq!(full, expected);
    let every = [
        &["task", "add", "often", "--run", "x", "--secret", "A=a"][..],
        &docker,
        &["--every", "60"],
    ]
    .concat();
    let json = world.run(&[&every[..], &["--json"]].concat()).await.json();
    assert_eq!(json["schedule"], json!({"every": 60}));
    let config = std::fs::read_to_string(world.support().join("config.yaml")).unwrap();
    assert!(config.starts_with("# mine\n"), "{config}");
    let secret = [&["task", "add", "secret", "--run", "x", "--secret", "A=a"][..], &docker].concat();
    let secret = world.run(&secret).await;
    assert_eq!(
        secret.stdout,
        "added task 'secret' (run it with `kinhin task run secret`)\nstore each secret with `kinhin task set-secret \
         ITEM` before the first run\n"
    );
}

/// `TaskCommand.add` does that too, so that the task keeps its times on another machine.
#[tokio::test]
async fn a_cron_expression_is_written_with_the_time_zone_of_this_machine() {
    let world = with_tasks("");
    let add = ["task", "add", "a", "--run", "x", "--cron", "0 3 * * *", "--json"];
    let added = world.run(&add).await;
    let added: Value = serde_json::from_str(&added.stdout).unwrap();
    let zone = added["schedule"]["timezone"].as_str().unwrap().to_owned();
    let config = std::fs::read_to_string(world.support().join("config.yaml")).unwrap();
    assert!(config.contains("timezone: ") && config.contains(&zone), "{config}");
}

#[tokio::test]
async fn a_task_that_cannot_run_here_is_added_with_a_warning() {
    let world = with_tasks("");
    // Neither a Tart VM on Linux and Windows nor one of this version on a Mac.
    let added = world
        .run(&["task", "add", "vm", "--run", "x", "--isolation", "strict"])
        .await;
    assert_eq!(added.code, 0, "{added:?}");
    assert!(added.stderr.starts_with("warning: it cannot run here: "), "{added:?}");
    let run = world.run(&["task", "run", "vm"]).await;
    assert_eq!(run.code, 4, "{run:?}");
    let listed = world.run(&["task", "list"]).await;
    assert!(listed.stdout.contains("cannot run"), "{listed:?}");
    let history = world.run(&["task", "history"]).await;
    assert_eq!(history.stdout, "no runs yet\n");
}

#[tokio::test]
async fn a_wrong_task_is_not_added() {
    let world = with_tasks("");
    let before = std::fs::read(world.support().join("config.yaml")).unwrap();
    for (arguments, code, expected) in [
        (&["--every", "soon"][..], 2, "use a number and a unit"),
        (&["--env", "=x"], 2, "use NAME=VALUE"),
        (&["--env", "x"], 2, "use NAME=VALUE"),
        (&["--retries", "often"], 2, "invalid value"),
        (&["--secret", "A=a", "--env-secret", "A=a"], 2, "given to both"),
        (&["--cron", "never"], 3, "never"),
        (&["--timezone", "UTC"], 3, "schedule"),
        (&["--isolation", "loose"], 3, "loose"),
    ] {
        let arguments = [&["task", "add", "t", "--run", "x"][..], arguments].concat();
        let refused = world.run(&arguments).await;
        assert_eq!(refused.code, code, "{refused:?}");
        assert!(refused.stderr.contains(expected), "{refused:?}");
    }
    assert_eq!(std::fs::read(world.support().join("config.yaml")).unwrap(), before);
    let twice = ["--env-secret", "A=a", "--env-secret", "A=b", "--runtime", "docker"];
    let arguments = [&["task", "add", "t", "--run", "x"][..], &twice].concat();
    assert_eq!(world.run(&arguments).await.code, 0);
}

#[tokio::test]
async fn the_tasks_are_listed_with_their_last_run() {
    let empty = with_tasks("").run(&["task", "list"]).await;
    assert!(empty.stdout.starts_with("no tasks (add one with "), "{empty:?}");

    let tasks = [
        shared("daily", ", schedule: {cron: 0 3 * * *, timezone: UTC}"),
        shared("off", ", schedule: {every: 6h}"),
        "{name: hand, run: curl -H token=ghp_0123456789abcdefghijklmnopqrstuvwxyzAB, isolation: none}".to_owned(),
    ];
    let world = with_tasks(&tasks.join(", "));
    let state = json!({"nextRun": "2026-06-11T03:00:00Z", "fingerprint": ""});
    let states = json!({"daily": state, "off": state}).to_string();
    world.write("state/tasks/schedule.json", &states);
    let runs = json!([run("0a1b2c3d", "daily", "2026-06-10T03:00:00Z", "failed")]).to_string();
    world.write("state/tasks/history/daily.json", &runs);
    let off = world.run(&["task", "disable", "off"]).await;
    assert_eq!(
        off.stdout,
        "task 'off' disabled (it keeps its history; `task run` still works)\n"
    );

    let listed = world.run(&["task", "list", "--json"]).await.json();
    let daily = json!({
        "name": "daily", "run": "make", "schedule": "0 3 * * * (UTC)", "isolation": "shared",
        "runsIn": "Docker container", "enabled": true, "nextRun": "2026-06-11T03:00:00Z", "lastStatus": "failed",
        "lastRunAt": "2026-06-10T03:01:00Z", "lastRunID": "0a1b2c3d",
    });
    assert_eq!(listed[0], daily);
    let off = json!({
        "name": "off", "run": "make", "schedule": "every 6h", "isolation": "shared", "runsIn": "Docker container",
        "enabled": false,
    });
    assert_eq!(listed[1], off);
    assert!(!listed.to_string().contains("ghp_"), "{listed}");

    let listed = world.run(&["task", "list"]).await.stdout;
    let lines: Vec<_> = listed.lines().collect();
    assert_eq!(lines.len(), 4, "{listed}");
    assert!(
        lines[0].starts_with("TASK            SCHEDULE         ISOLATION  RUNS IN "),
        "{listed}"
    );
    // The day is that of the time zone of this machine.
    assert!(
        lines[1].contains("  2026-06-1") && lines[1].contains("  failed 2026-06-"),
        "{listed}"
    );
    assert!(
        lines[2].starts_with("off (disabled)  every 6h         shared "),
        "{listed}"
    );
    assert!(lines[2].ends_with("  -"), "{listed}");
    assert!(
        lines[3].starts_with("hand            ad hoc           none "),
        "{listed}"
    );

    let on = world.run(&["task", "enable", "off", "--json"]).await.json();
    assert_eq!(on, json!({"task": "off", "enabled": true}));
    assert_eq!(
        world.run(&["task", "enable", "off"]).await.stdout,
        "task 'off' enabled\n"
    );
    assert_eq!(
        world.run(&["task", "disable", "daily", "--json"]).await.json()["enabled"],
        false
    );
    // A folder where the lock belongs.
    std::fs::remove_file(stored(&world, "store.lock")).unwrap();
    std::fs::create_dir(stored(&world, "store.lock")).unwrap();
    let broken = world.run(&["task", "disable", "daily"]).await;
    assert_eq!(broken.code, 1, "{broken:?}");
}

#[tokio::test]
async fn the_runs_are_listed_and_have_logs() {
    let world = with_tasks(&[shared("a", ""), shared("b", "")].join(", "));
    let none = world.run(&["task", "logs", "a"]).await;
    assert_eq!(none.stderr, "kinhin: task 'a' has no runs yet\n");
    assert_eq!((none.code, none.stdout.as_str()), (1, ""));

    let mut failed = run("0a1b2c3d", "a", "2026-06-10T03:00:00Z", "failed");
    failed["reason"] = json!({"exited": {"code": 7}});
    let older = run("99999999", "a", "2026-06-09T03:00:00Z", "succeeded");
    let mut going = run("55555555", "b", "2026-06-10T03:00:30Z", "running");
    going.as_object_mut().unwrap().remove("endedAt");
    world.write("state/tasks/history/a.json", &json!([older, failed]).to_string());
    world.write("state/tasks/history/b.json", &json!([going]).to_string());
    world.write("state/tasks/logs/0a1b2c3d.log", "one\n\u{1b}[31mtwo\u{7}\nthree");

    let history = world.run(&["task", "history"]).await;
    let lines: Vec<_> = history.stdout.lines().collect();
    assert_eq!(lines.len(), 4, "{history:?}");
    assert!(
        lines[0].starts_with("RUN       TASK  STATUS     STARTED "),
        "{history:?}"
    );
    // The process that had it is gone.
    assert!(lines[1].starts_with("55555555  b     failed "), "{history:?}");
    assert!(
        lines[2].starts_with("0a1b2c3d  a     failed ") && lines[2].contains("  1m "),
        "{history:?}"
    );
    assert!(lines[2].ends_with(" 7"), "{history:?}");
    let one = world
        .run(&["task", "history", "a", "--limit", "1", "--json"])
        .await
        .json();
    assert_eq!(one, json!([failed]));
    let unknown = world.run(&["task", "history", "c"]).await;
    assert_eq!(
        (unknown.code, unknown.stderr.as_str()),
        (1, "kinhin: no task named 'c' (tasks: in the config)\n")
    );

    let log = world.run(&["task", "logs", "a"]).await;
    assert_eq!(log.stdout, "one\n\u{1b}[31mtwo\u{7}\nthree\n");
    assert!(
        log.stderr.starts_with("run 0a1b2c3d of a: failed, started 2026-06-"),
        "{log:?}"
    );
    let tail = world.run(&["task", "logs", "a", "--run", "0a", "--tail", "1"]).await;
    assert_eq!(tail.stdout, "three\n");
    let json = world.run(&["task", "logs", "a", "--json"]).await.json();
    assert_eq!(json, json!({"run": failed, "log": "one\n\u{1b}[31mtwo\u{7}\nthree"}));
    let empty = world.run(&["task", "logs", "a", "--run", "9999"]).await;
    assert_eq!((empty.code, empty.stdout.as_str()), (0, ""));
    let missing = world.run(&["task", "logs", "a", "--run", "77"]).await;
    assert_eq!(missing.stderr, "kinhin: task 'a' has no run '77'\n");
    let mut terminal = world;
    terminal.shows_in_terminal = true;
    let log = terminal.run(&["task", "logs", "a"]).await;
    // The colour stays and is turned off, the bell is gone.
    assert_eq!(log.stdout, "one\n\u{1b}[31mtwo\nthree\u{1b}[0m\n");
}

#[tokio::test]
async fn runs_that_cannot_be_marked_are_listed_all_the_same() {
    let world = with_tasks(&shared("a", ""));
    let runs = json!([run("0a1b2c3d", "a", "2026-06-10T03:00:00Z", "failed")]).to_string();
    world.write("state/tasks/history/a.json", &runs);
    // A folder where the lock belongs.
    std::fs::create_dir(stored(&world, "store.lock")).unwrap();
    let history = world.run(&["task", "history"]).await;
    assert_eq!(history.code, 0);
    assert!(
        history.stderr.starts_with("warning: could not mark interrupted runs: "),
        "{history:?}"
    );
}

#[tokio::test]
async fn a_daemon_is_asked_for_a_run() {
    let mut world = with_tasks(&shared("a", ""));
    world.daemon = Some(Script::new(&[]));
    let queued = world.run(&["task", "run", "a"]).await;
    assert_eq!(
        queued.stdout,
        "queued a run of 'a'; follow it with `kinhin task logs a`\n"
    );
    let json = world.run(&["task", "run", "a", "--json"]).await.json();
    let id = json["queued"].as_str().unwrap();
    assert_eq!(json["task"], "a");
    let requests = std::fs::read_dir(stored(&world, "triggers")).unwrap();
    let texts: Vec<_> = requests
        .map(|file| std::fs::read_to_string(file.unwrap().path()).unwrap())
        .collect();
    assert_eq!(texts.len(), 2);
    assert!(texts.iter().any(|text| text.contains(id)), "{texts:?}");
    std::fs::remove_dir_all(stored(&world, "triggers")).unwrap();
    std::fs::write(stored(&world, "triggers"), "").unwrap();
    assert_eq!(world.run(&["task", "run", "a"]).await.code, 1);
}

/// Its secret is not there, so the run fails before it looks for the Docker of this machine.
#[tokio::test]
async fn a_run_without_a_daemon_ends_in_the_history() {
    let world = with_tasks(&shared("a", ", secrets: {KEY: {keychain: api}}"));
    let failed = world.run(&["task", "run", "a"]).await;
    assert_eq!(failed.code, 1, "{failed:?}");
    assert!(
        failed.stdout.starts_with("run ") && failed.stdout.contains(": failed — "),
        "{failed:?}"
    );
    let json = world.run(&["task", "run", "a", "--json"]).await;
    assert_eq!((json.code, &json.json()["status"]), (1, &json!("failed")));
    assert_eq!(
        world
            .run(&["task", "history", "--json"])
            .await
            .json()
            .as_array()
            .unwrap()
            .len(),
        2
    );
}

/// With the shell of the system. On Windows kinhin's own command looks after it.
pub fn with_shell(name: &str, run: &str) -> World {
    let mut world = with_tasks(&format!("{{name: {name}, run: {run}, isolation: none}}"));
    world.executable = std::sync::Arc::new(|| Ok(env!("CARGO_BIN_EXE_kinhin").into()));
    for name in ["SystemRoot", "PATH"] {
        world
            .environment
            .extend(std::env::var_os(name).map(|value| (name.into(), value)));
    }
    world
}

#[tokio::test]
async fn a_run_without_a_daemon_shows_what_it_prints() {
    let world = with_shell("here", "echo one");
    let ended = world.run(&["task", "run", "here"]).await;
    assert_eq!(ended.code, 0, "{ended:?}");
    let lines: Vec<_> = ended.stdout.lines().collect();
    assert_eq!(lines.len(), 2, "{ended:?}");
    assert!(lines[0] == "one" && lines[1].ends_with(": succeeded"), "{ended:?}");
}

#[tokio::test]
async fn a_run_in_a_terminal_shows_what_it_prints_at_once() {
    let mut world = with_shell("here", "echo one");
    world.shows_in_terminal = true;
    let shown = world.run(&["task", "run", "here"]).await;
    assert_eq!(shown.stdout.lines().next(), Some("one"), "{shown:?}");
}

#[tokio::test]
async fn a_run_can_be_told_as_json_and_a_failure_with_its_code() {
    let world = with_shell("here", "echo one");
    let json = world.run(&["task", "run", "here", "--json"]).await.json();
    assert_eq!((&json["status"], &json["exitCode"]), (&json!("succeeded"), &json!(0)));

    let failed = with_shell("fails", "exit 3").run(&["task", "run", "fails"]).await;
    assert_eq!(failed.code, 1);
    assert!(
        failed.stdout.contains(": failed — ") && failed.stdout.contains('3'),
        "{failed:?}"
    );
}

#[tokio::test]
async fn an_interrupt_ends_the_run_first() {
    let world = with_shell("long", "sleep 600");
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = world.run(&["task", "run", "long"]).await;
    assert_eq!(ended.code, 130, "{ended:?}");
    assert!(ended.stdout.contains(": cancelled"), "{ended:?}");
}

#[tokio::test]
async fn a_machine_that_is_not_set_up_right_runs_no_task() {
    let mut world = World::new();
    let commands = [
        &["task", "add", "a", "--run", "x"][..],
        &["task", "list"],
        &["task", "run", "a"],
        &["task", "logs", "a"],
        &["task", "history"],
        &["task", "enable", "a"],
        &["task", "check", "a"],
    ];
    // There is no config, then no name for the instances.
    for _ in 0..2 {
        for command in commands {
            assert_ne!(world.run(command).await.code, 0, "{command:?}");
        }
        world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    }
    world.is_deaf = true;
    let deaf = world.run(&["task", "run", "a"]).await;
    assert!(deaf.stderr.contains("cannot listen for signals"), "{deaf:?}");
}
