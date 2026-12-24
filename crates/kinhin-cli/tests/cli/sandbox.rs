//! `kinhin sandbox`: `SandboxCommandTests`.

use kinhin_schema::rpc::IsolationStatusReply;

use crate::world::World;

/// No test can count on a machine with the sandbox, so only what holds everywhere is looked at.
#[tokio::test]
async fn the_status_needs_no_daemon_and_no_config() {
    let world = World::new();
    let shown = world.run(&["sandbox", "status"]).await;
    assert!(shown.stdout.starts_with("tasks can"), "{}", shown.stderr);
    let json = world.run(&["sandbox", "status", "--json"]).await;
    let found: IsolationStatusReply = serde_json::from_str(&json.stdout).unwrap();
    let is_usable = found.engine.unwrap().iter().all(|check| check.ok);
    let quiet = world.run(&["sandbox", "status", "-q"]).await;
    assert_eq!((quiet.code == 0, quiet.stdout.as_str()), (is_usable, ""));
    assert_eq!([shown.code, json.code], [quiet.code; 2]);
}

#[tokio::test]
async fn what_only_a_mac_has_is_refused() {
    let world = World::new();
    for command in [
        &["sandbox", "install", "--users", "3"][..],
        &["sandbox", "setup", "--dry-run"],
        &["sandbox", "uninstall"],
        &["sandbox", "allow-own-user"],
        &["sandbox", "refuse-own-user"],
    ] {
        let refused = world.run(command).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (1, ""), "{command:?}");
        assert!(!refused.stderr.is_empty(), "{command:?}");
    }
}
