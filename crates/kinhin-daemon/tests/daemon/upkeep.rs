//! `alerts_test` and `credential_repair`.

use std::sync::atomic::Ordering;

use kinhin_core::paths::Platform;
use kinhin_schema::rpc::{CredentialRepairReply, RpcMethod};
#[cfg(unix)]
use kinhin_testkit::command::Reply;
use serde_json::json;

use crate::calls::refusal;
#[cfg(unix)]
use crate::world::until;
use crate::world::{CONFIG, Running, World, ask};

const HOOK: &str = "alerts: {enabled: false, webhooks: [{name: ops, url: 'https://hooks.example.com/s3cr3t'}]}\n";

#[tokio::test]
async fn a_test_message_is_sent_while_alerts_are_off() {
    let world = World::new();
    world.configure(&format!("{CONFIG}{HOOK}"));
    let daemon = world.start().await;
    let ops = json!({"name": "ops"});
    let answer = daemon.client.command_with(RpcMethod::AlertsTest, &ops).await.unwrap();
    assert!(answer.payload.is_none());
    assert_eq!(*world.outside.told.lock().unwrap(), ["ops test Firing None"]);

    let why = refusal(&daemon.client, RpcMethod::AlertsTest, &json!({"name": "dev"})).await;
    assert_eq!(why, "no alert webhook named 'dev' (configured: ops)");
    world.outside.has_no_webhooks.store(true, Ordering::SeqCst);
    let why = refusal(&daemon.client, RpcMethod::AlertsTest, &ops).await;
    assert!(why.contains("must be an https URL"), "{why}");
    assert!(!why.contains("s3cr3t") && !daemon.logged("s3cr3t"));
    daemon.end().await.unwrap();
}

/// The store of another system.
#[tokio::test]
async fn a_store_that_does_not_open_is_not_repaired() {
    let mut world = World::empty();
    world.platform = Platform::MacOs;
    world.environment = Vec::new();
    let daemon = world.start().await;
    let why = refusal(&daemon.client, RpcMethod::CredentialRepair, &json!({})).await;
    assert!(why.contains("could not list the stored tokens"), "{why}");
    daemon.end().await.unwrap();
}

/// A world whose tokens are in the file of Linux, which every Unix can use.
#[cfg(unix)]
fn with_stored_tokens() -> World {
    let mut world = World::empty();
    world.platform = Platform::Linux;
    world.environment = Vec::new();
    world
}

async fn repair(daemon: &Running) -> CredentialRepairReply {
    ask(&daemon.client, RpcMethod::CredentialRepair).await
}

#[tokio::test]
async fn tokens_of_the_environment_need_no_repair() {
    let world = World::new();
    let daemon = world.start().await;
    let found = repair(&daemon).await;
    assert!(found.environment_mode && !found.verified);
    assert_eq!((found.total, found.restored), (0, 0));
    assert!(world.outside.task_commands.calls().is_empty());
    daemon.end().await.unwrap();
}

#[cfg(unix)]
#[tokio::test]
async fn the_tokens_are_read_again_in_a_new_process() {
    let world = with_stored_tokens();
    let daemon = world.start().await;
    let nothing = repair(&daemon).await;
    assert_eq!(
        (nothing.environment_mode, nothing.total, nothing.verified),
        (false, 0, false)
    );
    for name in ["ops", "dev"] {
        let token = json!({"webhook": name, "token": "a-very-secret-token"});
        let store = daemon.client.command_with(RpcMethod::CredentialSet, &token);
        store.await.unwrap();
    }
    let rows = r#"[{"account": "alerts:ops", "legacy": false, "ok": true}]"#;
    let runner = &world.outside.task_commands;
    runner.on(
        "keychain-verify",
        [Reply::says(rows), Reply::fails(2, "locked"), Reply::Hangs],
    );
    let found = repair(&daemon).await;
    assert!(found.verified && found.blocked.is_empty(), "{found:?}");
    assert_eq!((found.total, found.restored, found.gone.len()), (1, 1, 1));
    assert_eq!(runner.calls(), [["kinhin", "keychain-verify"]]);

    let found = repair(&daemon).await;
    assert_eq!((found.total, found.restored, found.verified), (2, 2, false));
    assert!(daemon.logged("could not read the tokens in a new process: it gave no answer"));

    // One at a time: the user may be looking at a question.
    let client = &daemon.client;
    let first = client.command(RpcMethod::CredentialRepair, None);
    let second = async {
        until("the first one waits", async || runner.calls().len() == 3).await;
        refusal(client, RpcMethod::CredentialRepair, &json!({})).await
    };
    tokio::select! {
        _ = first => panic!("the first one never ends"),
        why = second => assert!(why.contains("already"), "{why}"),
    }
    assert!(!daemon.logged("a-very-secret-token"));
    drop(daemon.ask_to_end());
}
