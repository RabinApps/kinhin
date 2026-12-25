//! What runs jobs on the machine, for the setup wizard and the page about the runtimes.

use std::collections::BTreeMap;

use kinhin_config::{DEFAULT_IMAGE, LINUX_IMAGE};
use kinhin_daemon::{ContainerFindings, ImageFound, Programs, TartFindings, TartImage};
use kinhin_domain::RuntimeHealth;
use kinhin_schema::rpc::{
    PinImageReply, PinImageRequest, RpcMethod, RunnerImageState, RuntimeId, RuntimeToolHealth, RuntimesStatusReply,
    SetupStatusReply, SetupToolState,
};

use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::calls::refusal;
use crate::world::{CONFIG, World, ask, read};

#[tokio::test]
async fn the_tools_are_shown_before_there_is_a_config() {
    let world = World::empty();
    *world.outside.programs.lock().unwrap() = Programs {
        docker: Some("/usr/bin/docker".into()),
        homebrew: Some("/usr/bin/brew".into()),
        ..Programs::default()
    };
    world.outside.docker.lock().unwrap().image = Some(ImageFound::No);
    let daemon = world.start().await;
    let setup: SetupStatusReply = ask(&daemon.client, RpcMethod::SetupStatus).await;
    let docker = &setup.tools[0];
    assert!(setup.homebrew);
    assert_eq!(docker.state, SetupToolState::Installed);
    assert_eq!(
        (docker.image.name.as_str(), &docker.image.state),
        (LINUX_IMAGE, &RunnerImageState::Missing)
    );
    let runtimes: RuntimesStatusReply = ask(&daemon.client, RpcMethod::RuntimesStatus).await;
    let docker = &runtimes.tools[0];
    assert_eq!(docker.health, RuntimeToolHealth::Ready);
    // Nobody knows the labels without a config.
    assert!(docker.path.is_some() && docker.labels.is_empty());
    daemon.end().await.unwrap();
}

/// What a Mac says.
#[tokio::test]
async fn apple_containers_are_shown_where_they_are() {
    let world = World::new();
    *world.outside.container.lock().unwrap() = Some(ContainerFindings {
        program: Some("/usr/local/bin/container".into()),
        health: RuntimeHealth::Ready,
        blocked: None,
        has_kernel: true,
        missing_images: Some(Ok(Vec::new())),
    });
    let daemon = world.start().await;
    let runtimes: RuntimesStatusReply = ask(&daemon.client, RpcMethod::RuntimesStatus).await;
    let apple = &runtimes.tools[1];
    assert_eq!(
        (apple.runtime.clone(), apple.image.name.as_str()),
        (RuntimeId::AppleContainer, LINUX_IMAGE)
    );
    assert!(
        apple.labels.contains(&"kinhin-container".to_owned()),
        "{:?}",
        apple.labels
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn vms_are_shown_where_they_are() {
    let world = World::empty();
    *world.outside.tart.lock().unwrap() = Some(TartFindings {
        program: Some("/opt/homebrew/bin/tart".into()),
        health: RuntimeHealth::Ready,
        blocked: None,
        has_softnet: true,
        image: Some(Ok(TartImage::Missing)),
        base: None,
        named: BTreeMap::new(),
        overlaps: Vec::new(),
    });
    let daemon = world.start().await;
    let tart = async || {
        let runtimes: RuntimesStatusReply = ask(&daemon.client, RpcMethod::RuntimesStatus).await;
        runtimes.tools[1].clone()
    };
    let before = tart().await;
    assert_eq!((before.runtime, before.labels), (RuntimeId::Tart, Vec::new()));
    assert_eq!(
        (before.image.name.as_str(), before.image.state),
        (DEFAULT_IMAGE, RunnerImageState::Missing)
    );
    world.configure(&format!("{CONFIG}image: mine\nimage_labels: [big]\n"));
    let after = tart().await;
    assert_eq!(after.image.name, "mine");
    assert!(after.labels.contains(&"big".to_owned()), "{:?}", after.labels);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_tools_are_those_of_the_config_also_while_it_is_refused() {
    let world = World::new();
    let daemon = world.start().await;
    let named = CONFIG.replace("image: runner", "image: mine") + "labels: [fast]\n";
    for config in [named.clone(), named.replace("scope: acme/api", "scope: a b")] {
        world.configure(&config);
        let runtimes: RuntimesStatusReply = ask(&daemon.client, RpcMethod::RuntimesStatus).await;
        let docker = &runtimes.tools[0];
        assert_eq!(docker.image.name, "mine");
        assert!(docker.labels.contains(&"fast".to_owned()), "{:?}", docker.labels);
    }
    world.outside.docker.lock().unwrap().health = Some(RuntimeHealth::Broken("it sleeps".to_owned()));
    let setup: SetupStatusReply = ask(&daemon.client, RpcMethod::SetupStatus).await;
    assert_eq!(setup.tools[0].problem.as_deref(), Some("it sleeps"));
    // A machine that breaks down while it is asked is an error, not a tool that is missing.
    world.outside.panics.store(true, std::sync::atomic::Ordering::SeqCst);
    for method in [RpcMethod::SetupStatus, RpcMethod::RuntimesStatus] {
        daemon.client.command(method, None).await.unwrap_err();
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_base_image_is_pinned_to_what_its_registry_has() {
    let registry = MockServer::start().await;
    let token = ResponseTemplate::new(200).set_body_string(r#"{"token": "t"}"#);
    Mock::given(path("/token")).respond_with(token).mount(&registry).await;
    let digest = format!("sha256:{}", "a".repeat(64));
    for (tag, answer) in [
        (
            "1",
            ResponseTemplate::new(200).insert_header("Docker-Content-Digest", digest.as_str()),
        ),
        ("private", ResponseTemplate::new(401)),
        ("broken", ResponseTemplate::new(500)),
    ] {
        let manifest = Mock::given(path(format!("/v2/me/base/manifests/{tag}")));
        manifest.respond_with(answer).mount(&registry).await;
    }
    // It needs no config: a setup asks for it too.
    let world = World::empty();
    let daemon = world.start().await;
    let host = registry.address().to_string();
    let of = |tag: &str| PinImageRequest {
        reference: format!("{host}/me/base:{tag}"),
    };
    let answer = daemon.client.command_with(RpcMethod::PinImage, &of("1")).await;
    let pinned: PinImageReply = read(answer.unwrap());
    assert_eq!(pinned.reference, format!("{host}/me/base:1@{digest}"));
    assert_eq!(pinned.message, format!("Pinned to {digest}"));

    let why = async |asked: PinImageRequest| refusal(&daemon.client, RpcMethod::PinImage, &asked).await;
    let expected = format!("could not resolve a digest for {host}/me/base:broken: registry answered HTTP 500");
    assert_eq!(why(of("broken")).await, expected);
    let private = why(of("private")).await;
    let expected = format!("'{host}/me/base:private' is not a public image on {host}");
    assert!(private.starts_with(&expected), "{private}");
    let pinned = why(PinImageRequest {
        reference: pinned.reference,
    })
    .await;
    assert!(
        pinned.ends_with("already digest-pinned — there is nothing to resolve"),
        "{pinned}"
    );
    let option = why(PinImageRequest {
        reference: "--privileged".to_owned(),
    })
    .await;
    assert_eq!(
        option,
        "'--privileged' is not a usable image reference: must not start with '-'"
    );
    daemon.end().await.unwrap();
}
