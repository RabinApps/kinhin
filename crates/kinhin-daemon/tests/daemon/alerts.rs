//! `alerts:` of a daemon and of a fleet in the terminal. What is told when has its tests in `kinhin-features`.

use std::sync::atomic::Ordering;

use kinhin_schema::rpc::{DoctorReply, RpcMethod};

use crate::world::{CONFIG, World, until};

const HOOK: &str = "alerts: {enabled: true, webhooks: [{name: ops, url: 'https://hooks.example.com/x', \
                    headers_keychain: ops}]}\n";

fn with_token(mut world: World) -> World {
    world
        .environment
        .push(("KINHIN_TOKEN_ALERTS_OPS", "a-token".to_owned()));
    world
}

fn has_told(world: &World, line: &str) -> bool {
    world.outside.told.lock().unwrap().iter().any(|told| told == line)
}

#[tokio::test]
async fn a_daemon_tells_the_webhooks_of_the_config_it_has() {
    let world = with_token(World::new());
    world.refuse("the token was refused");
    let daemon = world.start().await;
    let status = daemon.status().await;
    assert!(!status.running && status.alerts.is_some(), "{status:?}");
    // The first config has no webhooks.
    assert_eq!(world.outside.told.lock().unwrap().len(), 0);
    world.configure(&format!("{CONFIG}{HOOK}"));
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    let fired = r#"ops startup Firing Some(Ok(Some("a-token")))"#;
    until("the webhook hears it", async || has_told(&world, fired)).await;
    daemon.client.command(RpcMethod::Start, None).await.unwrap();
    let resolved = r#"ops startup Resolved Some(Ok(Some("a-token")))"#;
    until("it hears the end", async || has_told(&world, resolved)).await;
    assert!(!daemon.logged("engine rebuilt"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_doctor_looks_for_the_token_of_a_webhook() {
    let world = World::new();
    world.configure(&format!("{CONFIG}{HOOK}"));
    let look = async |world: &World| -> DoctorReply { world.workshop().0.doctor(false).await.unwrap() };
    let found = look(&world).await;
    assert!(!found.ready && !found.alerts.unwrap().ok);
    let found = look(&with_token(world)).await;
    assert!(found.alerts.unwrap().ok);
}

#[tokio::test]
async fn a_machine_that_can_send_nothing_still_has_a_fleet() {
    let world = World::new();
    world.outside.has_no_webhooks.store(true, Ordering::SeqCst);
    let daemon = world.start().await;
    assert!(daemon.status().await.running);
    assert!(daemon.logged("alerts are off: "));
    daemon.end().await.unwrap();
}
