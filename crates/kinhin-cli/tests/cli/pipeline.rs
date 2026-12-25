//! `pipeline`. Its texts are tested beside it, in `src/commands/pipeline/tests.rs`.

use std::sync::Arc;

use serde_json::{Value, json};

use crate::live::{Fixed, left_after, screens};
use crate::start::status;
use crate::status::FarFuture;
use crate::world::{Reply, Script, World};

fn fleet(ids: &[&str]) -> (&'static str, Reply) {
    let mut fleet = status(true, false);
    let record = |id| json!({"id": id, "phase": "busy", "createdAt": 0.0, "updatedAt": 0.0});
    let idle = json!({"id": "idle", "phase": "ready", "createdAt": 0.0, "updatedAt": 0.0});
    fleet["records"] = ids.iter().map(record).chain([idle]).collect();
    ("status", Ok(Some(fleet)))
}

/// A pipeline whose current job is in this state.
fn detail(state: &str) -> Value {
    json!({
        "forge": "github", "title": "CI", "state": "running", "granularity": "step", "fetchedAt": 0.0, "jobs": [
            {"id": "2", "name": "lint", "state": "succeeded", "isCurrent": false, "steps": []},
            {"id": "1", "name": "build", "state": state, "startedAt": 0.0, "isCurrent": true, "steps": [
                {"name": "Checkout", "state": "succeeded"}, {"name": "Test", "state": state},
            ]},
        ],
    })
}

fn log(text: &str, truncated: bool) -> (&'static str, Reply) {
    let log = json!({"fetchedAt": 0.0, "scope": "step", "text": text, "truncated": truncated});
    ("pipeline_log", Ok(Some(log)))
}

const NO_LOG: (&str, Reply) = ("pipeline_log", Ok(None));

fn world(replies: &[(&'static str, Reply)]) -> (World, Arc<Script>) {
    let script = Script::new(replies);
    let mut world = World::with_daemon(&script);
    world.clock = Arc::new(Fixed(60));
    (world, script)
}

fn one(state: &str, output: (&'static str, Reply)) -> (World, Arc<Script>) {
    world(&[fleet(&["vm-1"]), ("pipeline_detail", Ok(Some(detail(state)))), output])
}

#[tokio::test]
async fn it_shows_what_the_instances_run() {
    let (world, script) = one("running", NO_LOG);
    let text = world.run(&["pipeline"]).await;
    assert_eq!((text.code, text.stderr.as_str()), (0, ""));
    let expected = "\
GitHub · CI  (vm-1)
state: running

✓ lint  [Succeeded]
◐ build  [Running · 1m 00s · started 1m ago · this VM]
    ✓ Checkout
    ◐ Test
";
    assert_eq!(text.stdout, expected);
    let named = world.run(&["pipelines", "vm-1", "--job", "lint"]).await;
    assert!(
        named.stdout.contains("GitHub exposes no steps for this job."),
        "{named:?}"
    );
    assert_eq!(script.requests(), [json!({"id": "vm-1"}), json!({"id": "vm-1"})]);
}

#[tokio::test]
async fn a_script_gets_every_instance() {
    let (world, _) = world(&[
        fleet(&["vm-1", "vm-2", "vm-3"]),
        ("pipeline_detail", Ok(Some(detail("running")))),
        ("pipeline_detail", Ok(None)),
        (
            "pipeline_detail",
            Ok(Some(json!({
                "forge": "github", "title": "CI", "state": "running", "granularity": "step", "fetchedAt": 0.0,
                "jobs": [],
            }))),
        ),
    ]);
    let all = world.run(&["pipeline", "--json"]).await.json();
    let ids: Vec<_> = all.as_array().unwrap().iter().map(|entry| &entry["vm"]).collect();
    assert_eq!(ids, ["vm-1", "vm-2", "vm-3"]);
    assert_eq!(all[0]["pipeline"]["jobs"][1]["startedAt"], "2001-01-01T00:00:00Z");
    assert_eq!(all[1], json!({"vm": "vm-2"}));
}

/// Swift prints all jobs.
#[tokio::test]
async fn a_script_gets_only_the_job_it_asks_for() {
    let mut other = detail("running");
    other["jobs"].as_array_mut().unwrap().remove(1);
    let (world, _) = world(&[
        fleet(&["vm-1", "vm-2", "vm-3"]),
        ("pipeline_detail", Ok(Some(detail("running")))),
        ("pipeline_detail", Ok(Some(other))),
        ("pipeline_detail", Ok(None)),
    ]);
    let found = world.run(&["pipeline", "--json", "--job", "build"]).await.json();
    assert_eq!(found.as_array().unwrap().len(), 2, "{found}");
    assert_eq!(found[0]["pipeline"]["jobs"].as_array().unwrap().len(), 1);
    assert_eq!(found[1], json!({"vm": "vm-3"}));
    let (world, _) = one("running", NO_LOG);
    let unknown = world.run(&["pipeline", "--json", "--job", "deploy"]).await;
    let why = "no job matches 'deploy'; jobs: lint, build";
    assert_eq!((unknown.code, unknown.json()), (1, json!({"code": 1, "error": why})));
}

#[tokio::test]
async fn the_output_of_a_step_is_apart_from_what_is_said_about_it() {
    let secret = "ghp_0123456789abcdefghijABCDEFGHIJ012345";
    let (world, script) = one("running", log(&format!("a\n{secret}\n"), true));
    let shown = world.run(&["pipeline", "--step", "2"]).await;
    assert_eq!(shown.code, 0);
    assert!(
        shown.stdout.starts_with("a\n") && !shown.stdout.contains(secret),
        "{shown:?}"
    );
    let about = "── build › Test · running ──\n(showing only the most recent output)\n";
    assert_eq!(shown.stderr, about);
    let whole = world.run(&["pipeline", "vm-1", "--log", "--job", "lint"]).await;
    assert!(whole.stderr.starts_with("── lint · succeeded ──\n"), "{whole:?}");
    let step = json!({"id": "vm-1", "jobID": "1", "stepIndex": 1});
    let job = json!({"id": "vm-1", "jobID": "2"});
    let asked: Vec<_> = script
        .requests()
        .into_iter()
        .filter(|asked| asked.get("jobID").is_some())
        .collect();
    assert_eq!(asked, [step, job]);
    let document = world.run(&["pipeline", "--step", "checkout", "--json"]).await.json();
    assert_eq!(document["fetchedAt"], "2001-01-01T00:00:00Z");
    assert!(!document["text"].as_str().unwrap().contains(secret), "{document}");
}

#[tokio::test]
async fn a_step_without_output_says_so() {
    let (world, _) = one("running", NO_LOG);
    for (arguments, about) in [
        (
            &["pipeline", "--step", "test"][..],
            "── build › Test · running ──\nGitHub has no output for this step (yet).\n",
        ),
        (
            &["pipeline", "--log"],
            "── build · running ──\nGitHub has no output for this job (yet).\n",
        ),
    ] {
        let shown = world.run(arguments).await;
        assert_eq!(
            (shown.code, shown.stdout.as_str(), shown.stderr.as_str()),
            (0, "", about)
        );
    }
    assert_eq!(world.run(&["pipeline", "--log", "--json"]).await.json(), Value::Null);
}

#[tokio::test(start_paused = true)]
async fn the_output_is_followed_until_the_step_ends() {
    let (world, _) = world(&[
        fleet(&["vm-1"]),
        ("pipeline_detail", Ok(Some(detail("running")))),
        ("pipeline_detail", Ok(Some(detail("running")))),
        ("pipeline_detail", Ok(Some(detail("failed")))),
        log("one\n", false),
        log("one\n", false),
        log("one\ntwo\n", false),
    ]);
    let followed = world.run(&["pipeline", "--step", "Test", "--follow"]).await;
    assert_eq!((followed.code, followed.stdout.as_str()), (0, "one\ntwo\n"));
    assert_eq!(followed.stderr, "── build › Test · running ──\n── failed ──\n");
}

#[tokio::test(start_paused = true)]
async fn an_instance_can_end_while_it_is_followed() {
    let running = ("pipeline_detail", Ok(Some(detail("running"))));
    let (world, _) = world(&[
        fleet(&["vm-1"]),
        running,
        ("pipeline_detail", Ok(None)),
        log("one", false),
    ]);
    let follow = ["pipeline", "--log", "-f"];
    let ended = world.run(&follow).await;
    let about = "── build · running ──\n(job finished)\n";
    assert_eq!(
        (ended.code, ended.stdout.as_str(), ended.stderr.as_str()),
        (0, "one\n", about)
    );
    let idle = world.run(&follow).await;
    assert_eq!((idle.code, idle.stderr.as_str()), (0, "vm-1: no job is running.\n"));
}

#[tokio::test(start_paused = true)]
async fn a_view_ends_with_ctrl_c() {
    let (world, _) = one("running", log("one", false));
    let watched = left_after(&world, 3, &["pipeline", "--watch"]).await;
    let screens = screens(&watched.stdout);
    assert_eq!((watched.code, screens.len()), (0, 2));
    assert!(screens[0].starts_with("\nGitHub · CI  (vm-1)\n"), "{watched:?}");
    assert!(screens[0].ends_with("\n(refreshing every 2s — Ctrl-C to exit)\n"));
    let followed = left_after(&world, 4, &["pipeline", "--log", "--follow"]).await;
    assert_eq!((followed.code, followed.stdout.as_str()), (0, "one\n"));
    for arguments in [
        &["pipeline", "vm-9", "--watch"][..],
        &["pipeline", "vm-9", "--log", "--follow"],
    ] {
        assert_eq!(left_after(&world, 60, arguments).await.code, 1);
    }
}

#[tokio::test]
async fn what_is_not_there_has_the_exit_code_1() {
    let (one, _) = one("running", NO_LOG);
    let (several, _) = world(&[fleet(&["vm-1", "vm-2"])]);
    let (none, _) = world(&[fleet(&[])]);
    let (empty, _) = world(&[
        fleet(&["vm-1"]),
        (
            "pipeline_detail",
            Ok(Some(json!({
                "forge": "github", "title": "CI", "state": "running", "granularity": "step", "fetchedAt": 0.0,
                "jobs": [],
            }))),
        ),
    ]);
    for (world, arguments, why) in [
        (&one, &["vm-9"][..], "no VM 'vm-9' (see: kinhin status)"),
        (&one, &["--step", "0"], "no step matches '0'; steps: Checkout, Test"),
        (
            &one,
            &["--step", "nope"],
            "no step matches 'nope'; steps: Checkout, Test",
        ),
        (&one, &["--log", "--job", "x"], "no job matches 'x'; jobs: lint, build"),
        (
            &several,
            &["--log"],
            "name a VM (kinhin pipeline VM …); busy: vm-1, vm-2",
        ),
        (&none, &["--log"], "no VM is running a job"),
        (&empty, &["--log"], "no job matches ''; jobs: "),
    ] {
        let outcome = world.run(&[&["pipeline"], arguments].concat()).await;
        assert_eq!((outcome.code, outcome.stderr), (1, format!("kinhin: {why}\n")));
    }
    let idle = none.run(&["pipeline"]).await;
    assert_eq!((idle.code, idle.stdout.as_str()), (0, "no VM is running a job.\n"));
}

#[tokio::test]
async fn it_says_why_it_cannot() {
    let alone = World::new().run(&["pipeline"]).await;
    let text = "kinhin: no daemon running; pipelines are read from a running daemon (kinhin daemon install)\n";
    assert_eq!((alone.code, alone.stderr.as_str()), (4, text));
    let (mut world, _) = one("running", NO_LOG);
    for (arguments, why) in [
        (&["--watch", "--json"][..], "--watch and --json cannot be combined"),
        (
            &["--follow"],
            "--follow needs --step or --log (use --watch to refresh the pipeline view)",
        ),
        (
            &["--log", "--follow", "--json"],
            "output is followed with --follow, and not as --json or with --watch",
        ),
        (
            &["--log", "--watch"],
            "output is followed with --follow, and not as --json or with --watch",
        ),
    ] {
        let outcome = world.run(&[&["pipeline"], arguments].concat()).await;
        assert_eq!(outcome.code, 2);
        assert!((outcome.stdout + &outcome.stderr).contains(why), "{arguments:?}");
    }
    world.clock = Arc::new(FarFuture);
    assert_eq!(world.run(&["pipeline"]).await.code, 1);
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    assert_eq!(world.run(&["pipeline", "--log"]).await.code, 1);
    for method in ["status", "pipeline_detail", "pipeline_log"] {
        let answers = [
            (method, Err("busy")),
            fleet(&["vm-1"]),
            ("pipeline_detail", Ok(Some(detail("running")))),
        ];
        let refusing = World::with_daemon(&Script::new(&answers));
        assert_eq!(refusing.run(&["pipeline", "--log"]).await.code, 4, "{method}");
    }
    for answers in [
        vec![("status", Err("busy"))],
        vec![fleet(&["vm-1"]), ("pipeline_detail", Err("busy"))],
    ] {
        let refusing = World::with_daemon(&Script::new(&answers));
        assert_eq!(refusing.run(&["pipeline", "--json"]).await.code, 4);
    }
}
