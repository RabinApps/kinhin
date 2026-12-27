//! `start`: `StartCommandTests`, and `scripts/golden/expected/start-unconfigured.txt`.

use std::io;

use serde_json::{Value, json};

use crate::world::{Script, World};

/// A status with only what every daemon sends.
pub fn status(running: bool, paused: bool) -> Value {
    json!({
        "running": running, "paused": paused, "queueDepth": 0, "desired": 0, "capacityCap": 0, "jobCapacity": 0,
        "records": [], "updatedAt": 0.0,
    })
}

#[tokio::test]
async fn the_daemons_fleet_is_started() {
    let hint = ", but paused; `kinhin resume` lets it scale";
    let mut blocked = status(false, false);
    blocked["alerts"] = json!([{"source": "queue:a", "message": "x"}, {"source": "startup", "message": "no token"}]);
    let cases = [
        (
            status(true, false),
            None,
            0,
            "the daemon's fleet is already running".to_owned(),
        ),
        (
            status(true, true),
            None,
            0,
            format!("the daemon's fleet is already running{hint}"),
        ),
        (
            status(false, false),
            Some(status(true, false)),
            0,
            "daemon fleet started (`kinhin stop` stops it)".to_owned(),
        ),
        (
            status(false, false),
            Some(status(true, true)),
            0,
            format!("daemon fleet started{hint}"),
        ),
        (
            status(false, false),
            Some(blocked),
            4,
            "the fleet did not start: no token".to_owned(),
        ),
        (
            status(false, false),
            Some(status(false, false)),
            4,
            "the fleet did not start; `kinhin logs` may say why".to_owned(),
        ),
    ];
    for (before, after, code, text) in cases {
        let mut replies = vec![("status", Ok(Some(before)))];
        replies.extend(after.clone().map(|after| ("status", Ok(Some(after)))));
        let daemon = Script::new(&replies);
        let outcome = World::with_daemon(&daemon).run(&["start"]).await;
        assert_eq!(outcome.code, code, "{text}");
        if code == 0 {
            assert_eq!(outcome.stdout, format!("{text}\n"));
        } else {
            assert_eq!(outcome.stderr, format!("kinhin: {text}\n"));
        }
        assert_eq!(daemon.calls().contains(&"start".to_owned()), after.is_some());
    }
}

#[tokio::test]
async fn a_daemon_that_refuses_or_breaks_is_a_failure() {
    let stopped = || ("status", Ok(Some(status(false, false))));
    let cases = [
        (vec![("status", Err("busy"))], "kinhin: busy\n"),
        (vec![stopped(), ("start", Err("no config"))], "kinhin: no config\n"),
        (vec![stopped(), ("status", Err("gone"))], "kinhin: gone\n"),
        (
            vec![("status", Ok(Some(json!(1))))],
            "kinhin: could not read the daemon's answer: ",
        ),
    ];
    for (replies, text) in cases {
        let outcome = World::with_daemon(&Script::new(&replies)).run(&["start"]).await;
        assert_eq!(outcome.code, 4);
        assert!(outcome.stderr.starts_with(text), "{}", outcome.stderr);
    }
}

pub const ACCOUNT: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'http://127.0.0.1:1', allow_insecure_http: true}]\n";
/// Nothing asks a registry about newer images.
pub const DOCKER: &str =
    "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\nimage_updates: {mode: off}\n";

/// Without a daemon the fleet runs in the terminal. There is no Docker and no forge here, so it is told to end at once.
#[tokio::test]
async fn without_a_daemon_the_fleet_runs_here() {
    let mut world = World::new();
    world.set("KINHIN_TOKEN_GITEA", "a-token");
    world.set("KINHIN_DOCKER_PATH", "no-docker");
    world.write("config.yaml", &format!("{ACCOUNT}{DOCKER}"));
    let outcome = world.run(&["start"]).await;
    // Whether it had started by then does not matter.
    assert!(
        outcome.stdout.ends_with("\nstopping…\n") || outcome.code == 4,
        "{outcome:?}"
    );
}

#[tokio::test]
async fn what_is_missing_has_an_exit_code_of_its_own() {
    let world = World::new();
    let missing = world.run(&["start"]).await;
    assert_eq!(missing.code, 3);
    assert!(
        missing.stderr.starts_with("kinhin: config not found at "),
        "{missing:?}"
    );

    world.write("config.yaml", DOCKER);
    let unconfigured = world.run(&["start"]).await;
    let config = world.support().join("config.yaml");
    let text = format!(
        "kinhin: config has no forge yet — set your repo (or a gitea: section) in {} first\n",
        config.display()
    );
    assert_eq!((unconfigured.code, unconfigured.stderr), (3, text));

    world.write("config.yaml", &format!("{ACCOUNT}{DOCKER}warm_pool: 1\n"));
    let unsupported = world.run(&["start"]).await;
    assert_eq!(unsupported.code, 3);
    assert!(
        unsupported.stderr.contains("asks for more: warm_pool."),
        "{unsupported:?}"
    );

    world.write("config.yaml", &format!("{ACCOUNT}{DOCKER}"));
    let no_token = world.run(&["start"]).await;
    let text = "kinhin: no account has a token stored. See: kinhin auth list, then kinhin auth set --account NAME\n";
    assert_eq!((no_token.code, no_token.stderr.as_str()), (5, text));
}

/// The token file is damaged on Linux, and on macOS a debug build has no store. Windows would open the real one of this user.
#[cfg(unix)]
#[tokio::test]
async fn a_store_that_cannot_be_read_is_an_auth_failure() {
    let mut world = World::new();
    world.set("KINHIN_TOKEN_STORE", "");
    world.write("config.yaml", &format!("{ACCOUNT}{DOCKER}"));
    world.write("tokens-com.kinhin.runner.json", "nonsense");
    let outcome = world.run(&["start"]).await;
    assert_eq!(outcome.code, 5, "{outcome:?}");
    assert!(!outcome.stderr.contains("no account has a token"), "{outcome:?}");
}

#[tokio::test]
async fn nothing_starts_that_could_not_be_ended() {
    let mut world = World::new();
    world.listen = || Err(io::ErrorKind::Unsupported.into());
    for command in ["start", "daemon"] {
        let outcome = world.run(&[command]).await;
        assert_eq!(outcome.code, 1);
        assert!(
            outcome.stderr.starts_with("kinhin: cannot listen for signals: "),
            "{outcome:?}"
        );
    }
    world.is_deaf = true;
    let outcome = world.run(&["daemon", "restart"]).await;
    assert_eq!(outcome.code, 1);
    assert!(outcome.stderr.starts_with("kinhin: cannot listen for signals: "));
}

#[tokio::test]
async fn nothing_runs_without_a_way_to_mask_credentials() {
    let mut world = World::new();
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    for command in ["start", "daemon", "logs"] {
        let outcome = world.run(&[command]).await;
        assert_eq!(
            (outcome.code, outcome.stderr.as_str()),
            (1, "kinhin: cannot mask credentials: no such class\n")
        );
    }
}

/// `VMRecordTests`: a wrong prefix must never fall back to that of the real fleet.
#[tokio::test]
async fn a_wrong_instance_prefix_stops_every_command_that_makes_instances() {
    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "Not OK");
    world.answers = "a-secret-token\n".to_owned();
    for command in [
        &["start"][..],
        &["daemon"],
        &["status"],
        &["daemon", "restart"],
        &["setup", "repair", "host-agent"],
        &["config", "init"],
        &["config", "export"],
        &["config", "import", "-"],
        &["keychain-verify"],
        &["auth", "relay"],
        &["relay", "share"],
        &["start", "--relay", "https://relay.example.com"],
        &["alerts", "test"],
        &["alerts", "set-token", "ops", "--token-stdin"],
    ] {
        let outcome = world.run(command).await;
        assert_eq!(outcome.code, 1);
        assert!(outcome.stderr.contains("KINHIN_INSTANCE_PREFIX"), "{outcome:?}");
    }
}
