//! `doctor`: `DoctorCommandTests`. What it finds has its tests in `kinhin-daemon`.

use kinhin_schema::rpc::{DoctorReply, SetupProblem};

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
