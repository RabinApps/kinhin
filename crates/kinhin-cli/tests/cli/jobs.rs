//! `jobs` and `queue`. `JobsCommandTests` and `QueuePinCommandTests`.

use std::sync::Arc;

use serde_json::{Value, json};

use crate::live::{Fixed, left_after, screens};
use crate::start::status;
use crate::status::FarFuture;
use crate::world::{Script, World};

fn record(id: &str, more: Value) -> Value {
    let mut record = json!({"id": id, "phase": "busy", "createdAt": 0.0, "updatedAt": 0.0});
    let more: serde_json::Map<_, _> = serde_json::from_value(more).unwrap();
    record.as_object_mut().unwrap().extend(more);
    record
}

/// Two jobs run, one is not named yet, and two of five that wait are listed.
fn fleet() -> Value {
    let mut fleet = status(true, false);
    fleet["records"] = json!([
        record("kinhin-9", json!({})),
        record("kinhin-2", json!({"job": "old", "repos": ["acme/a", "acme/b"]})),
        record(
            "kinhin-1",
            json!({"platform": "github", "runningJobs": [
                {"job": "build", "repo": "acme/api", "runner": "kinhin-1", "startedAt": 808.0, "enqueuedAt": 0.0},
            ]})
        ),
        record("kinhin-3", json!({"phase": "ready"})),
    ]);
    fleet["queueDepth"] = json!(9);
    fleet["queuePolledAt"] = json!(1000.0);
    fleet["queueByForge"] = json!({"github": 4, "gitea": 1});
    fleet["queuedJobs"] = json!([
        {"name": "lint", "repo": "acme/api", "forge": "github", "enqueuedAt": 700.0, "position": 1, "id": "github#7"},
        {"name": "te\u{1b}[31mst\n  #9  fake", "forge": "gitea", "enqueuedAt": 970.0, "position": 2, "pinned": true,
         "image": "golden", "unservable": "no image provides kinhin-xcode"},
    ]);
    fleet
}

fn world(fleet: Value) -> World {
    let mut world = World::with_daemon(&Script::new(&[("status", Ok(Some(fleet)))]));
    world.clock = Arc::new(Fixed(1_000));
    world
}

const RUNNING: &str = "\
running (3)
  JOB                  REPO            FORGE   ON        RUNNING
  build                acme/api        github  kinhin-1  3m12s
  old                  acme/a, acme/b  -       kinhin-2  -
  (job not named yet)  -               -       kinhin-9  -
";

const QUEUED: &str = "\
queued (5) · oldest first
  #       JOB              REPO      FORGE   IMAGE   WAITING  ID
  #1      lint             acme/api  github  -       5m00s    github#7
  ▲ next  test   #9  fake  -         gitea   golden  30s      -
  unservable: test   #9  fake (gitea): no image provides kinhin-xcode
  … and 3 more
";

#[tokio::test]
async fn it_shows_what_runs_and_what_waits() {
    let world = world(fleet());
    for (arguments, expected) in [
        (&["jobs"][..], format!("{RUNNING}\n{QUEUED}")),
        (&["jobs", "--running"], RUNNING.to_owned()),
        // The last one counts.
        (&["jobs", "--queued", "--running"], RUNNING.to_owned()),
        (&["jobs", "--queued"], QUEUED.to_owned()),
        (&["queue"], QUEUED.to_owned()),
    ] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, outcome.stderr.as_str()), (0, ""));
        assert_eq!(outcome.stdout, expected, "{arguments:?}");
    }
}

// JobsCommandTests, the SIZE column
#[tokio::test]
async fn a_job_that_asks_for_a_size_shows_it() {
    let mut fleet = fleet();
    fleet["records"] = json!([]);
    fleet["queueDepth"] = json!(3);
    fleet["queueByForge"] = json!({"gitea": 3});
    fleet["queuedJobs"] = json!([
        {"name": "lint", "forge": "gitea", "position": 1},
        {"name": "build", "forge": "gitea", "position": 2, "resources": {"cpus": 8, "memoryGB": 16}},
        {"name": "docs", "forge": "gitea", "position": 3, "resources": {"cpus": 1}},
    ]);
    let outcome = world(fleet).run(&["queue"]).await;
    let expected = "\
queued (3) · oldest first
  #   JOB    REPO  FORGE  SIZE                        WAITING
  #1  lint   -     gitea  -                           -
  #2  build  -     gitea  8 CPUs and 16 GB of memory  -
  #3  docs   -     gitea  1 CPU                       -
";
    assert_eq!(outcome.stdout, expected);
}

#[tokio::test]
async fn one_account_is_enough() {
    let world = world(fleet());
    let github = world.run(&["jobs", "--forge", "GitHub"]).await.stdout;
    assert!(github.starts_with("running (1)\n"), "{github}");
    assert!(github.contains("\nqueued (4) · oldest first\n"), "{github}");
    assert!(github.ends_with("  … and 3 more\n"), "{github}");
    assert!(!github.contains("gitea") && !github.contains("kinhin-9"), "{github}");
    let gitea = world.run(&["queue", "--forge", "gitea", "--json"]).await.json();
    assert_eq!(gitea["jobs"]["queued"][0]["position"], 1);
    assert_eq!(gitea["jobs"]["queueDepth"], 1);
    let nobody = world.run(&["jobs", "--forge", "nobody"]).await.stdout;
    assert_eq!(nobody, "running (0)\n  none\n\nqueued (0)\n  none\n");
}

#[tokio::test]
async fn a_script_gets_dates_it_can_read() {
    let world = world(fleet());
    let all = world.run(&["jobs", "--json"]).await.json();
    let jobs = &all["jobs"];
    assert_eq!((&all["daemonRunning"], &jobs["polled"]), (&json!(true), &json!(true)));
    assert_eq!(jobs["running"][0]["startedAt"], "2001-01-01T00:13:28Z");
    assert_eq!(jobs["running"][0]["vm"], "kinhin-1");
    assert_eq!(jobs["queued"][0]["enqueuedAt"], "2001-01-01T00:11:40Z");
    assert_eq!(jobs["unattributedBusy"], json!(["kinhin-9"]));
    assert_eq!(
        (&jobs["queueDepth"], &jobs["queueByForge"]["github"]),
        (&json!(5), &json!(4))
    );
    let running = &world.run(&["jobs", "--running", "--json"]).await.json()["jobs"];
    assert_eq!((&running["queued"], &running["queueDepth"]), (&json!([]), &json!(0)));
    let queued = &world.run(&["queue", "--json"]).await.json()["jobs"];
    assert_eq!(
        (&queued["running"], &queued["unattributedBusy"]),
        (&json!([]), &json!([]))
    );
}

#[tokio::test]
async fn an_older_daemon_only_counts() {
    let mut old = status(true, false);
    old["queueDepth"] = json!(4);
    let text = "queued (4) · oldest first\n  4 waiting; this daemon does not list them (update kinhin to see them)\n";
    assert_eq!(world(old).run(&["queue"]).await.stdout, text);
    let mut long = status(true, false);
    long["queueDepth"] = json!(2);
    long["queuedJobs"] = json!([{"name": "a", "forge": "f", "enqueuedAt": -6500.0}, {"name": "b", "forge": "f"}]);
    let text = "queued (2) · oldest first\n  #  JOB  REPO  FORGE  WAITING\n  -  a    -     f      2h05m\n  -  b    -     f      \
                   -\n";
    assert_eq!(world(long).run(&["queue"]).await.stdout, text);
}

#[tokio::test]
async fn without_a_daemon_there_is_nothing_to_show() {
    let mut world = World::new();
    let text = world.run(&["jobs"]).await;
    assert_eq!((text.code, text.stdout.as_str()), (1, "daemon: not running\n"));
    let document = world.run(&["queue", "--json"]).await;
    assert_eq!((document.code, document.json()), (1, json!({"daemonRunning": false})));
    world.clock = Arc::new(FarFuture);
    assert_eq!(world.run(&["jobs"]).await.code, 1);
    let refusing = World::with_daemon(&Script::new(&[("status", Err("busy"))]));
    let refused = refusing.run(&["jobs"]).await;
    let text = "kinhin: daemon rejected the request: busy\n";
    assert_eq!((refused.code, refused.stderr.as_str()), (4, text));
}

#[tokio::test(start_paused = true)]
async fn a_view_is_made_again_until_the_user_leaves() {
    let answers = [("status", Ok(Some(status(true, false)))), ("status", Ok(Some(fleet())))];
    let mut world = World::with_daemon(&Script::new(&answers));
    world.clock = Arc::new(Fixed(1_000));
    let left = left_after(&world, 3, &["jobs", "--running", "--watch"]).await;
    assert_eq!(left.code, 0);
    assert_eq!(screens(&left.stdout), ["running (0)\n  none\n", RUNNING]);
    // A script gets one document after the other, and no control characters.
    let left = left_after(&world, 3, &["queue", "--watch", "--json"]).await;
    assert_eq!((left.code, left.stdout.matches("daemonRunning").count()), (0, 2));
    assert!(!left.stdout.contains('\u{1b}'));
}

#[tokio::test(start_paused = true)]
async fn a_view_ends_when_the_daemon_refuses() {
    let answers = [("status", Ok(Some(status(true, false)))), ("status", Err("busy"))];
    let world = World::with_daemon(&Script::new(&answers));
    assert_eq!(left_after(&world, 60, &["jobs", "--watch"]).await.code, 4);
}

#[tokio::test]
async fn a_job_is_pinned_and_let_go() {
    let script = Script::new(&[]);
    let world = World::with_daemon(&script);
    let more = "its runtime gets priority for the next VM when it can take one, pinned jobs in order. The forge still \
                picks which job a runner takes.";
    for (arguments, expected) in [
        (&["queue", "next", "github#7"][..], format!("pinned github#7: {more}\n")),
        (
            &["queue", "next", "github#7", "--at", "2"],
            format!("pinned github#7 at place 2: {more}\n"),
        ),
        (
            &["queue", "clear", "github#7"],
            "cleared the pin on github#7\n".to_owned(),
        ),
    ] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, outcome.stdout), (0, expected));
    }
    assert_eq!(script.calls(), ["pin_queued_job", "pin_queued_job", "unpin_queued_job"]);
    // People count from 1.
    let first = json!({"id": "github#7"});
    let second = json!({"id": "github#7", "index": 1});
    assert_eq!(script.requests(), [first.clone(), second, first]);
}

#[tokio::test]
async fn a_pin_needs_a_daemon_and_a_job() {
    let next = ["queue", "next", "x"];
    let alone = World::new().run(&next).await;
    let text = "kinhin: no daemon running; pinning works through the daemon (kinhin daemon install)\n";
    assert_eq!((alone.code, alone.stderr.as_str()), (4, text));
    for (why, code) in [("no queued job has the id x", 2), ("not now", 4)] {
        let refusing = World::with_daemon(&Script::new(&[("pin_queued_job", Err(why))]));
        let refused = refusing.run(&next).await;
        assert_eq!(refused.code, code);
        assert!(refused.stderr.contains(why), "{refused:?}");
    }
}

#[tokio::test]
async fn the_oldest_job_of_an_account_comes_first() {
    let mut fleet = status(true, false);
    let job = |name: &str, enqueued: f64| json!({"name": name, "forge": "f", "enqueuedAt": enqueued});
    let undated = json!({"name": "c", "forge": "f"});
    fleet["queuedJobs"] = json!([undated, job("b", 2.0), job("a", 1.0)]);
    let found = world(fleet).run(&["queue", "--forge", "F", "--json"]).await.json();
    let queued = found["jobs"]["queued"].as_array().unwrap();
    let names: Vec<_> = queued.iter().map(|job| (&job["name"], &job["position"])).collect();
    assert_eq!(
        names,
        [
            (&json!("a"), &json!(1)),
            (&json!("b"), &json!(2)),
            (&json!("c"), &json!(3))
        ]
    );
}
