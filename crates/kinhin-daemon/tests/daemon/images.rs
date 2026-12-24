//! The images of the containers, over a scripted `docker` command. `ImageBuildServiceUpdateTests`.

use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_daemon::{Candidate, ImageError, ImageSource, SetupError, UpdateStatus};
use kinhin_domain::{CategorizedError, ErrorCategory, LinuxPlatform};
use kinhin_testkit::command::{FakeRunner, Reply};
use tokio_util::sync::CancellationToken;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::machine::{install, this_machine};
use crate::world::{CONFIG, World};

/// `world` gets a Docker, which `runner` answers for.
fn with_docker(world: &World) -> Arc<FakeRunner> {
    let (workshop, _writer) = world.workshop();
    let runner = Arc::new(FakeRunner::new());
    let mut machine = this_machine(world, &workshop, runner.clone());
    machine.docker = Some(install(world.folder.path(), "docker"));
    *world.outside.images.lock().unwrap() = Some(machine);
    runner
}

/// A registry that has version `sha256:aa` of everything.
async fn registry() -> MockServer {
    let server = MockServer::start().await;
    let token = ResponseTemplate::new(200).set_body_string(r#"{"token":"t0k"}"#);
    Mock::given(path("/token")).respond_with(token).mount(&server).await;
    let version = ResponseTemplate::new(200).insert_header("Docker-Content-Digest", "sha256:aa");
    let image = Mock::given(path("/v2/me/base/manifests/24"));
    image.respond_with(version).mount(&server).await;
    server
}

#[tokio::test]
async fn an_image_is_followed_and_made_again() {
    let server = registry().await;
    let reference = format!("{}/me/base:24", server.address());
    let world = World::empty();
    let docker = format!("image: mine, platform: linux/arm64, base_image: '{reference}'");
    world.configure(&(CONFIG.replace("image: runner", &docker) + "image_bake_timeout: 45m\n"));
    let runner = with_docker(&world);
    let images = world.workshop().0.images().await.unwrap();
    assert_eq!(images.bake.step_timeout.as_secs(), 45 * 60);
    assert_eq!(images.bake.platform, LinuxPlatform::Arm64);
    let candidate = images.candidate.clone().unwrap();
    assert_eq!(candidate.image, "docker:mine");
    assert_eq!(images.baked(&candidate).await, None);

    let cancel = CancellationToken::new();
    images.update(&cancel).await.unwrap();
    assert_eq!(images.baked(&candidate).await.as_deref(), Some("sha256:aa"));
    let digest = "sha256:aa".to_owned();
    assert_eq!(images.check(&candidate).await, UpdateStatus::UpToDate { digest });
    let other = Candidate {
        reference: "debian:13".to_owned(),
        ..candidate
    };
    assert_eq!(images.baked(&other).await, None);
    let has = |argument: &str| {
        let calls = runner.calls();
        calls.iter().any(|call| call.iter().any(|word| word == argument))
    };
    assert!(has(&format!("{reference}@sha256:aa")));

    images.prepare(&images.bake, &cancel).await.unwrap();
    assert!(has(&reference));

    runner.on("images", [Reply::says("mine:latest\t650MB\n")]);
    let installed = images.installed(&cancel).await.unwrap();
    assert!(installed[0].is_configured);
    let names = ["mine".to_owned()];
    let targets = images.plan_deletion(&names, &installed).unwrap();
    images.remove(&targets, &cancel).await.unwrap();
    assert!(has("mine:latest"));
}

/// The agents an image gets are those of the forges with a token.
#[tokio::test]
async fn an_image_needs_a_token() {
    let mut world = World::empty();
    world.environment.pop();
    let runner = with_docker(&world);
    let images = world.workshop().0.images().await.unwrap();
    assert_eq!(images.bake.target, "kinhin-ci-linux");
    // That of the machine.
    assert_eq!(images.bake.platform, LinuxPlatform::Amd64);
    let cancel = CancellationToken::new();
    let error = images.prepare(&images.bake, &cancel).await.unwrap_err();
    assert!(matches!(error, ImageError::NoCredentials));

    world.configure(CONFIG);
    let images = world.workshop().0.images().await.unwrap();
    let error = images.prepare(&images.bake, &cancel).await.unwrap_err();
    assert!(matches!(error, ImageError::NoCredentials));

    // The Keychain of a Mac, which this build cannot open or does not have.
    world.environment.clear();
    world.platform = kinhin_core::paths::Platform::MacOs;
    let images = world.workshop().0.images().await.unwrap();
    for result in [
        images.prepare(&images.bake, &cancel).await,
        images.update(&cancel).await,
    ] {
        let error = result.unwrap_err();
        assert!(matches!(error, ImageError::Credentials(_)));
        assert_ne!(error.category(), ErrorCategory::Config);
    }
    assert!(runner.calls().is_empty());
}

#[tokio::test]
async fn a_config_that_is_wrong_is_no_missing_one() {
    let world = World::empty();
    world.outside.panics.store(true, Ordering::SeqCst);
    let error = world.workshop().0.images().await.err().unwrap();
    assert!(matches!(error, SetupError::Broken(_)));
    world.configure("docker: {image: ''}");
    let error = world.workshop().0.images().await.err().unwrap();
    assert!(matches!(error, SetupError::Invalid(_)));
}
