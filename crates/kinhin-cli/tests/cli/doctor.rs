//! `doctor`: `DoctorCommandTests`. What it finds has its tests in `kinhin-daemon`.

use kinhin_domain::BuildKind;
use kinhin_schema::rpc::{DoctorReply, SetupProblem};
use serde_json::Value;

use crate::world::World;

const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'http://127.0.0.1:1'}]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
";

/// A machine without Docker, whatever this one has.
fn world() -> World {
    let mut world = World::new();
    let nowhere = world.folder.path().join("docker").display().to_string();
    world.set("KINHIN_DOCKER_PATH", &nowhere);
    world
}

/// The same document as the RPC, so that a client reads both alike.
#[tokio::test]
async fn it_needs_no_daemon_and_exits_with_1_when_something_is_wrong() {
    let mut world = world();
    let outcome = world.run(&["doctor", "--json"]).await;
    let found: DoctorReply = serde_json::from_value(outcome.json()).unwrap();
    assert_eq!((outcome.code, found.ready), (1, false));
    assert_eq!(found.setup_problem, Some(SetupProblem::ConfigMissing));

    world.write("config.yaml", CONFIG);
    let outcome = world.run(&["doctor", "--json"]).await;
    let found: DoctorReply = serde_json::from_value(outcome.json()).unwrap();
    assert_eq!(found.setup_problem, Some(SetupProblem::NoToken));
    assert_eq!(found.token_checks, None);

    world.set("KINHIN_TOKEN_GITEA", "a-token");
    let text = world.run(&["doctor", "--check-tokens"]).await;
    assert_eq!((text.code, text.stderr.as_str()), (1, ""));
    assert!(text.stdout.starts_with("kinhin doctor\n"), "{}", text.stdout);
    for part in ["\n  tok gitea:  stored ✓\n", "\n  tok check:  gitea: FAILED ✗ — "] {
        assert!(text.stdout.contains(part), "{part}: {}", text.stdout);
    }
    let quiet = world.run(&["doctor", "-q"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str(), quiet.stderr.as_str()), (1, "", ""));

    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["doctor"]).await.code, 1);
}

/// Each check of `document`, with whether it is good.
fn names(document: &Value) -> Vec<(&Value, &Value)> {
    let checks = document["checks"].as_array().unwrap();
    checks.iter().map(|check| (&check["id"], &check["ok"])).collect()
}

/// `scripts/golden/expected/setup.txt`, as far as another machine than a Mac can say the same.
#[tokio::test]
async fn the_checklist_of_a_new_setup_shows_the_same_checks() {
    let mut world = world();
    let doctor = world.run(&["doctor", "--json"]).await.json();
    for command in [&["setup", "status"][..], &["setup-status"]] {
        let with = |flag| [command, &[flag]].concat();
        let list = world.run(&with("--json")).await;
        assert_eq!(list.code, 1);
        let list = list.json();
        // Not the details: the free disk space changes between two commands.
        assert_eq!((names(&list), &list["ready"]), (names(&doctor), &doctor["ready"]));
        let gaps = list["notChecked"].as_array().unwrap();
        assert!(gaps.contains(&"toolchain-cache".into()), "{gaps:?}");
        let text = world.run(command).await;
        assert_eq!((text.code, text.stderr.as_str()), (1, ""));
        let config = "  → Create Config (kinhin config init)\n";
        assert!(text.stdout.contains(config), "{}", text.stdout);
        assert!(text.stdout.ends_with("\nready: no\n"), "{}", text.stdout);
        let quiet = world.run(&with("-q")).await;
        assert_eq!((quiet.code, quiet.stdout.as_str(), quiet.stderr.as_str()), (1, "", ""));
    }
    // One that cannot look at all says so.
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["setup", "status"]).await.code, 1);
}

/// `KINHIN_TRIAL_BITBUCKET_DOCKER` lets a debug build on Linux serve strict Bitbucket jobs in Docker, and nothing else.
#[tokio::test]
async fn only_a_trial_serves_strict_bitbucket() {
    let mut world = world();
    let config = CONFIG.replace(
        "{name: gitea, forge: gitea, scope: acme/api, instance: 'http://127.0.0.1:1'}",
        "{name: team, forge: bitbucket, scope: team/project}",
    );
    world.write("config.yaml", &config);
    world.set("KINHIN_TRIAL_BITBUCKET_DOCKER", "1");
    for build in [BuildKind::Debug, BuildKind::Release] {
        world.build = build;
        let outcome = world.run(&["doctor", "--json"]).await;
        let found: DoctorReply = serde_json::from_value(outcome.json()).unwrap();
        let is_served = found.security.unwrap().refused_accounts.is_empty();
        assert_eq!(is_served, cfg!(target_os = "linux") && build == BuildKind::Debug);
    }
}
