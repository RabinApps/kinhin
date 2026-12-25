//! `kinhin bench`. What each suite measures has its tests in `kinhin-features`.

use std::env::consts::EXE_SUFFIX;
use std::fs;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_daemon::{DaemonLock, lock_path};
use kinhin_domain::HostOs;
use kinhin_testkit::command::Reply;
use serde_json::{Value, json};
use tokio::sync::mpsc::unbounded_channel;

use crate::world::{Script, World};

const CONFIG: &str = "accounts: [{name: a, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
isolation: shared
";

fn report() -> Value {
    let text = include_str!("../../../kinhin-features/src/bench/samples/swift-report.json");
    serde_json::from_str(text).unwrap()
}

/// A fleet with a VM that is in this `phase`.
fn fleet(phase: &str) -> Value {
    let record = json!({"id": "vm", "phase": phase, "createdAt": 0.0, "updatedAt": 0.0});
    json!({
        "running": true, "paused": false, "queueDepth": 0, "desired": 0, "capacityCap": 0, "jobCapacity": 0,
        "records": [record], "updatedAt": 0.0,
    })
}

/// A run in this `state`, with what else there is to say.
fn status(state: &str, more: &Value) -> Value {
    let mut run = json!({
        "elapsedSeconds": 1.5, "runID": "r1", "startedAt": "2026-12-20T16:41:32Z", "state": state,
        "progress": {"completed": [], "phase": "running", "suite": "boot", "runtime": "docker"},
    });
    run.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
    run
}

/// A daemon that measures, and says these things about it one after the other.
fn daemon(phase: &str, statuses: &[Value]) -> Arc<Script> {
    let mut replies = vec![
        ("ping", Ok(Some(json!({"pong": true})))),
        ("status", Ok(Some(fleet(phase)))),
        ("bench_start", Ok(Some(json!({"runID": "r1"})))),
    ];
    replies.extend(statuses.iter().map(|status| ("bench_status", Ok(Some(status.clone())))));
    Script::new(&replies)
}

fn finished() -> Value {
    status("finished", &json!({"report": report()}))
}

#[tokio::test(start_paused = true)]
async fn the_daemon_measures_when_one_runs() {
    let running = || status("running", &json!({}));
    let silent = status("running", &json!({"progress": {"completed": [], "phase": ""}}));
    let script = daemon("deleting", &[silent, running(), running(), finished()]);
    let world = World::with_daemon(&script);
    let done = world.run(&["bench", "boot", "--project", "."]).await;
    let lines = "… started r1 in the daemon (Ctrl-C cancels it)\n… boot › docker\n";
    assert_eq!(done.stderr, lines);
    let file = world.support().join("bench");
    let place = format!("\n\nreport: {}", file.display());
    assert!(done.stdout.contains(&place), "{}", done.stdout);
    let asked = script
        .requests()
        .into_iter()
        .find(|asked| asked.get("suites").is_some());
    let asked = asked.unwrap();
    assert_eq!(
        (&asked["suites"], &asked["confirmed"]),
        (&json!(["boot"]), &json!(true))
    );
    // The daemon has another working directory.
    let folder = asked["projectPath"].as_str().unwrap();
    assert!(folder.starts_with(world.folder.path().to_str().unwrap()), "{folder}");

    let script = daemon("deleting", &[finished()]);
    let document = World::with_daemon(&script).run(&["bench", "--json"]).await;
    assert_eq!(document.json()["runID"], report()["runID"]);
    assert_eq!(document.code, done.code);
}

#[tokio::test(start_paused = true)]
async fn a_report_without_failures_exits_with_0() {
    let mut good = report();
    good["suites"] = json!([]);
    let script = daemon("deleting", &[status("finished", &json!({"report": good}))]);
    assert_eq!(World::with_daemon(&script).run(&["bench"]).await.code, 0);
    let suite = json!({"name": "boot", "runtime": "docker", "status": "failed", "steps": [], "notes": []});
    good["suites"] = json!([suite]);
    let script = daemon("deleting", &[status("finished", &json!({"report": good}))]);
    let bad = World::with_daemon(&script).run(&["bench"]).await;
    assert_eq!(bad.code, 1, "{bad:?}");
}

#[tokio::test(start_paused = true)]
async fn a_fleet_with_instances_is_only_paused_when_someone_agrees() {
    let run = async |answers: &str, is_interactive: bool, arguments: &[&str]| {
        let script = daemon("busy", &[finished()]);
        let world = World {
            answers: answers.to_owned(),
            is_interactive,
            ..World::with_daemon(&script)
        };
        let done = world.run(arguments).await;
        (done, script.calls().contains(&"bench_start".to_owned()))
    };
    let (refused, has_started) = run("y\n", false, &["bench"]).await;
    let text = "kinhin: the fleet has 1 live VM(s) (1 busy) and a benchmark pauses it; pass --yes to allow that when not \
                running in a terminal\n";
    assert_eq!((refused.code, refused.stderr.as_str(), has_started), (2, text, false));
    for answer in ["", "n\n"] {
        let (declined, has_started) = run(answer, true, &["bench"]).await;
        let text = "kinhin: cancelled: the fleet was left running\n";
        assert_eq!((declined.code, declined.stderr.as_str(), has_started), (1, text, false));
    }
    let question = "the fleet has 1 live VM(s) (1 busy). Pause it while the benchmark runs? [y/N] ";
    for answer in ["Y\n", "yes\n"] {
        let (agreed, has_started) = run(answer, true, &["bench"]).await;
        assert!(agreed.stdout.starts_with(question) && has_started, "{agreed:?}");
    }
    let (given, has_started) = run("", false, &["bench", "--yes"]).await;
    assert!(!given.stdout.contains(question) && has_started, "{given:?}");
}

#[tokio::test(start_paused = true)]
async fn a_run_that_the_daemon_does_not_finish_says_why() {
    let nothing = json!({});
    for (end, code, text) in [
        (
            status("finished", &nothing),
            4,
            "benchmark step 'report' failed: the daemon returned no report",
        ),
        (
            status("failed", &json!({"error": "no Docker"})),
            4,
            "benchmark step 'benchmark' failed: no Docker",
        ),
        (
            status("failed", &nothing),
            4,
            "benchmark step 'benchmark' failed: unknown error",
        ),
        (status("cancelled", &nothing), 130, "cancelled"),
    ] {
        let script = daemon("deleting", &[end]);
        let failed = World::with_daemon(&script).run(&["bench"]).await;
        assert_eq!(failed.code, code);
        assert!(failed.stderr.ends_with(&format!("kinhin: {text}\n")), "{failed:?}");
    }
    let ping = ("ping", Ok(Some(json!({"pong": true}))));
    let script = Script::new(&[ping.clone(), ("status", Err("broken"))]);
    let failed = World::with_daemon(&script).run(&["bench"]).await;
    assert_eq!((failed.code, failed.stderr.as_str()), (4, "kinhin: broken\n"));
    let replies = [
        ping.clone(),
        ("status", Ok(Some(fleet("deleting")))),
        ("bench_start", Ok(Some(json!({"runID": "r1"})))),
        ("bench_status", Err("no benchmark run 'r1'")),
    ];
    let lost = World::with_daemon(&Script::new(&replies)).run(&["bench"]).await;
    assert_eq!(lost.code, 4);
    assert!(lost.stderr.ends_with("kinhin: no benchmark run 'r1'\n"), "{lost:?}");
    let busy = ("bench_start", Err("a benchmark is already running (r0)"));
    let script = Script::new(&[ping, ("status", Ok(Some(fleet("deleting")))), busy]);
    let failed = World::with_daemon(&script).run(&["bench"]).await;
    let text = "kinhin: a benchmark is already running (r0)\n";
    assert_eq!((failed.code, failed.stderr.as_str()), (4, text));
}

#[tokio::test(start_paused = true)]
async fn ctrl_c_ends_the_run_in_the_daemon_too() {
    let running = || status("running", &json!({}));
    let script = daemon("deleting", &[running()]);
    let world = World::with_daemon(&script);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let asks_to_end = async {
        tokio::time::sleep(Duration::from_secs(5)).await;
        interrupt.send(()).unwrap();
    };
    let (ended, ()) = tokio::join!(world.run(&["bench"]), asks_to_end);
    assert_eq!(ended.code, 130);
    assert!(ended.stderr.ends_with("kinhin: cancelled\n"), "{ended:?}");
    assert_eq!(script.calls().last().unwrap(), "bench_cancel");
    assert_eq!(script.requests().last().unwrap(), &json!({"runID": "r1"}));

    // Before it has started.
    let script = daemon("busy", &[running()]);
    let world = World::with_daemon(&script);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    interrupt.send(()).unwrap();
    assert_eq!(world.run(&["bench"]).await.code, 130);
    assert_eq!(script.calls(), [""; 0]);

    // One whose daemon does not take it may go on.
    let mut world = World::new();
    let script = Script::new(&[
        ("ping", Ok(Some(json!({"pong": true})))),
        ("status", Ok(Some(fleet("deleting")))),
        ("bench_start", Ok(Some(json!({"runID": "r1"})))),
        ("bench_status", Ok(Some(running()))),
        ("bench_cancel", Err("broken")),
    ]);
    world.daemon = Some(script);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let asks_to_end = async {
        tokio::time::sleep(Duration::from_secs(5)).await;
        interrupt.send(()).unwrap();
    };
    let (failed, ()) = tokio::join!(world.run(&["bench"]), asks_to_end);
    assert!(failed.stderr.ends_with("kinhin: broken\n"), "{failed:?}");
}

/// The options that a daemon gets for a command line.
async fn asked(arguments: &[&str]) -> Value {
    let script = daemon("deleting", &[finished()]);
    let arguments = [&["bench", "--yes"], arguments].concat();
    let world = World::with_daemon(&script);
    fs::create_dir(world.folder.path().join("home")).unwrap();
    let done = world.run(&arguments).await;
    assert!(!done.stderr.contains("kinhin: "), "{done:?}");
    script
        .requests()
        .into_iter()
        .find(|asked| asked.get("suites").is_some())
        .unwrap()
}

/// `BenchCommandTests`
#[tokio::test(start_paused = true)]
async fn the_command_line_becomes_options() {
    let usual = asked(&[]).await;
    assert_eq!(usual["suites"], json!(["boot", "casual", "xcode", "large"]));
    assert_eq!(usual["intensity"], "quick");
    assert!(usual.get("runtimes").is_none_or(Value::is_null), "{usual}");
    assert_eq!(
        asked(&["large", "boot", "large"]).await["suites"],
        json!(["boot", "large"])
    );
    let some = asked(&["--toolchains", "node, go,", "--toolchains", "jq"]).await;
    assert_eq!(
        (&some["suites"], &some["toolchains"]),
        (&json!(["toolchains"]), &json!(["node", "go", "jq"]))
    );
    let all = asked(&["boot", "--all-toolchains"]).await;
    assert_eq!(
        (&all["suites"], &all["allToolchains"]),
        (&json!(["boot", "toolchains"]), &json!(true))
    );
    let every = asked(&[
        "--thorough",
        "--iterations",
        "5",
        "--runtime",
        "tart,container",
        "--runtime",
        "host",
        "--include-host",
        "--network",
        "https://example.com/x.git",
        "--project",
        "~",
        "--keep",
        "--force",
    ]);
    let every = every.await;
    assert_eq!(
        (&every["intensity"], &every["iterations"]),
        (&json!("thorough"), &json!(5))
    );
    assert_eq!(every["runtimes"], json!(["tart", "appleContainer", "host"]));
    assert_eq!(
        (&every["networkURL"], &every["projectPath"]),
        (&json!("https://example.com/x.git"), &json!("~"))
    );
    for flag in ["includeHost", "keep", "force"] {
        assert_eq!(every[flag], json!(true), "{flag}");
    }
    let open = asked(&["--runtime", "docker,all"]).await;
    assert!(open.get("runtimes").is_none_or(Value::is_null), "{open}");
}

#[tokio::test]
async fn a_wrong_command_line_is_refused_before_anything_starts() {
    let suites = "unknown suite 'fast': use boot, casual, xcode, large, toolchains, video";
    let runtimes = "unknown runtime 'podman': use tart, appleContainer, docker, host or all";
    let count = "invalid benchmark option: --iterations must be 1 to 10";
    let whole = "--iterations needs a whole number, got 'x'";
    for (arguments, code, text) in [
        (&["fast"][..], 2, suites),
        (&["--runtime", "podman"], 2, runtimes),
        (&["--iterations", "x"], 2, whole),
        (&["--iterations", "-1"], 4, count),
    ] {
        let script = daemon("deleting", &[finished()]);
        let refused = World::with_daemon(&script).run(&[&["bench"], arguments].concat()).await;
        assert_eq!((refused.code, refused.stderr), (code, format!("kinhin: {text}\n")));
        assert_eq!(script.calls(), [""; 0]);
    }
    let deaf = World {
        is_deaf: true,
        ..World::new()
    };
    assert!(deaf.run(&["bench"]).await.code > 0);
    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "Not a prefix");
    let refused = world.run(&["bench"]).await;
    assert_eq!(refused.code, 1, "{refused:?}");
    let both = World::new().run(&["bench", "--quick", "--thorough"]).await;
    assert_eq!(both.code, 2);
}

/// A machine with a Docker that works and has no images.
fn with_docker() -> World {
    let mut world = crate::image::world(CONFIG);
    // Docker on Windows would also be asked which containers it runs.
    world.tools.facts.os = HostOs::Linux;
    // It still can be run. Some systems take an empty file for a script that works.
    let docker = world.folder.path().join(format!("docker{EXE_SUFFIX}"));
    fs::write(docker, "#!/bin/sh\nexit 1\n").unwrap();
    world.runner.on("info", [Reply::says("29.1.3")]);
    world
}

const HERE: [&str; 4] = ["bench", "boot", "--runtime", "docker"];

#[tokio::test]
async fn without_a_daemon_it_measures_here() {
    let missing = with_docker().run(&HERE).await;
    assert_eq!((missing.code, missing.stdout.as_str()), (4, ""));
    let text =
        "… preflight\nkinhin: image 'runner' is not on this machine for docker; run `kinhin image prepare` first\n";
    assert_eq!(missing.stderr, text);

    let failed = World::new().run(&HERE).await;
    assert_eq!(failed.code, 3, "there is no config: {failed:?}");
    let world = with_docker();
    world.write("config.yaml", &format!("{CONFIG}max_project_images: 3\n"));
    let failed = world.run(&HERE).await;
    assert!(
        failed.stderr.contains("asks for more: max_project_images"),
        "{failed:?}"
    );
}

#[tokio::test]
async fn it_does_not_measure_beside_a_fleet_that_answers_nobody() {
    let world = with_docker();
    let lock = lock_path(&Paths::new(
        Platform::CURRENT,
        &Surroundings {
            support_directory: Some(world.support().into_os_string()),
            ..Surroundings::default()
        },
    ));
    let held = DaemonLock::acquire(&SystemOs, &lock).unwrap();
    let refused = world.run(&HERE).await;
    let text = "kinhin: a fleet runs in another terminal, or something else of kinhin works here; stop that first\n";
    assert_eq!((refused.code, refused.stderr.as_str()), (4, text));
    drop(held);
    fs::remove_file(&lock).unwrap();
    fs::create_dir(&lock).unwrap();
    let failed = world.run(&HERE).await;
    assert_eq!(failed.code, 4);
    assert!(failed.stderr.contains("daemon.lock"), "{failed:?}");
}

#[tokio::test]
async fn ctrl_c_ends_it_here_too() {
    let world = crate::image::world(CONFIG);
    world.runner.on("info", [Reply::Hangs]);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    interrupt.send(()).unwrap();
    let ended = world.run(&HERE).await;
    assert_eq!(ended.code, 130, "{ended:?}");
}
