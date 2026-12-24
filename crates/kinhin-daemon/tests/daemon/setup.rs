//! Setup mode: a daemon without a usable config or token keeps running and says why.

use std::sync::atomic::Ordering;

use kinhin_core::paths::Platform;
use kinhin_daemon::Error;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{AccountTokenReplaceRequest, HostInfoReply, RpcMethod, SetupProblem};

use crate::world::{CONFIG, Running, World};

/// What the status gives as the reason.
async fn reason(daemon: &Running) -> String {
    let status = daemon.status().await;
    assert!(!status.running);
    let alerts = status.alerts.unwrap();
    assert_eq!(alerts.len(), 1);
    assert_eq!(alerts[0].source, "startup");
    assert_eq!(status.last_error.as_ref(), Some(&alerts[0].message));
    alerts[0].message.clone()
}

async fn assert_reason(world: World, problem: SetupProblem, expected: &str) {
    let daemon = world.start().await;
    let reason = reason(&daemon).await;
    assert!(reason.contains(expected), "{expected}: {reason}");
    assert!(daemon.logged(&format!("no fleet yet: {reason}")));
    world.outside.panics.store(false, Ordering::SeqCst);
    let answer = daemon.client.command(RpcMethod::HostInfo, None).await.unwrap();
    let info: HostInfoReply = serde_json::from_slice(answer.payload.unwrap().document()).unwrap();
    assert_eq!((info.setup_complete, info.setup_problem), (false, Some(problem)));
    let refused = daemon.client.command(RpcMethod::Stop, None).await.unwrap_err();
    assert_eq!(
        refused.to_string(),
        format!("daemon rejected the request: the daemon has no fleet yet: {reason}")
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_status_says_what_is_in_the_way() {
    let configs = [
        ("accounts: [", SetupProblem::ConfigInvalid, "config: not valid YAML"),
        ("max_runners: many\n", SetupProblem::ConfigInvalid, "config: "),
        (
            "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\n",
            SetupProblem::NoAccounts,
            "no forge ready — add an account under `accounts:`",
        ),
    ];
    for (config, problem, expected) in configs {
        let world = World::empty();
        world.configure(config);
        assert_reason(world, problem, expected).await;
    }
    // Every setting that is not ported is named.
    let world = World::empty();
    world.configure(&format!("{CONFIG}warm_pool: 2\nmax_project_images: 3\n"));
    assert_reason(
        world,
        SetupProblem::Unsupported,
        "asks for more: max_project_images, warm_pool.",
    )
    .await;
    let world = World::empty();
    let without_docker = CONFIG.replace("docker: {image: runner, max_slots: 20}\n", "");
    world.configure(
        &without_docker
            .replace("default: docker", "default: tart")
            .replace("false", "true"),
    );
    // A Mac could have Tart, only this version cannot use it.
    let problem = if cfg!(target_os = "macos") {
        SetupProblem::Unsupported
    } else {
        SetupProblem::ConfigInvalid
    };
    assert_reason(world, problem, "config").await;

    assert_reason(World::empty(), SetupProblem::ConfigMissing, "config not found at ").await;
    let world = World::empty();
    world.write("config.yaml", b"\xff\xfe");
    assert_reason(world, SetupProblem::ConfigInvalid, "invalid utf-8").await;
    let world = World::empty();
    std::fs::create_dir_all(world.file("config.yaml")).unwrap();
    assert_reason(world, SetupProblem::ConfigInvalid, "config could not be read at ").await;
}

#[tokio::test]
async fn a_token_is_needed() {
    let mut world = World::new();
    world.environment.pop();
    assert_reason(
        world,
        SetupProblem::NoToken,
        "no account has a token in the environment ",
    )
    .await;

    let mut world = World::new();
    world.environment.clear();
    world.platform = Platform::MacOs;
    assert_reason(world, SetupProblem::Other, "cannot keep tokens on macOS yet").await;
}

#[tokio::test]
async fn a_machine_that_reaches_no_forge_or_breaks_down_is_no_reason_to_end() {
    let world = World::new();
    world.outside.has_no_connector.store(true, Ordering::SeqCst);
    assert_reason(world, SetupProblem::Other, "no certificates").await;
    let world = World::new();
    world.outside.panics.store(true, Ordering::SeqCst);
    assert_reason(world, SetupProblem::Other, "the config could not be applied: ").await;
}

#[tokio::test]
async fn whatever_may_have_changed_it_tries_again() {
    let token = || AccountTokenReplaceRequest {
        account: "gitea".to_owned(),
        token: SecretText::new("a-new-token".to_owned()),
    };
    for method in [
        RpcMethod::Start,
        RpcMethod::ReloadConfig,
        RpcMethod::ReplaceAccountToken,
    ] {
        let world = World::empty();
        world.write("restart-handoff.json", {
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap();
            let written = now.as_secs_f64() - 978_307_200.0;
            format!(r#"{{"paused": true, "stopped": false, "writtenAt": {written}}}"#)
        });
        let daemon = world.start().await;
        let ask = async || match &method {
            RpcMethod::ReplaceAccountToken => daemon.client.command_with(method.clone(), &token()).await,
            _ => daemon.client.command(method.clone(), None).await,
        };
        let refused = ask().await.unwrap_err();
        assert!(
            matches!(&refused, Error::Rejected(why) if why.contains("config not found")),
            "{refused}"
        );
        world.configure("nonsense: 1");
        ask().await.unwrap_err();
        assert!(reason(&daemon).await.contains("nonsense"), "the newest reason");
        world.configure(CONFIG);
        ask().await.unwrap();
        // What the restart had handed over still counts.
        let status = daemon.status().await;
        assert!(status.running && status.paused, "{method:?}");
        daemon.end().await.unwrap();
    }
}

/// `Daemon.answerWithoutEngine`: what a restart asks for is no error.
#[tokio::test]
async fn a_restart_can_go_on_without_a_fleet() {
    let world = World::empty();
    let daemon = world.start().await;
    for method in [
        RpcMethod::Drain,
        RpcMethod::Undrain,
        RpcMethod::Resume,
        RpcMethod::CancelTasks,
    ] {
        daemon.client.command(method, None).await.unwrap();
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_config_for_a_newer_version_works_and_warns() {
    let world = World::empty();
    world.configure(&format!("version: 99\nshiny: 1\n{CONFIG}"));
    let daemon = world.start().await;
    assert!(daemon.status().await.running);
    assert!(daemon.logged("shiny"));
    daemon.end().await.unwrap();
}
