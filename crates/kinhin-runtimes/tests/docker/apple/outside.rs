//! `AppleContainerOutsideInstanceTests`, and `AppleContainerStepEnvironmentTests` as far as they are about the container.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{LinuxPlatform, RepoRoute, Runtime, RuntimeError, StepEnvironmentKind};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, Error, OutsidePlan};
use tokio_util::sync::CancellationToken;

use super::Mac;
use crate::fake::{Answer, failure, ok};
use crate::outside::{FakeOutside, lives_outside, outside_route, steps};
use crate::{id, provider};

/// A Mac with the image of the default pool.
fn mac() -> Mac {
    let mac = Mac::new();
    mac.tool().always("image list", ok("img:latest\nother"));
    mac
}

fn outside(mac: &Mac, is_served: bool) -> (AppleContainerRuntime, Arc<FakeOutside>) {
    let (steps, runners) = steps(is_served);
    (mac.runtime().with_outside(steps), runners)
}

async fn provision(runtime: &AppleContainerRuntime, route: &RepoRoute) -> Result<(), RuntimeError> {
    let cancel = CancellationToken::new();
    runtime.provision(&id("kinhin-1"), route, &cancel).await
}

#[tokio::test]
async fn an_instance_is_its_helper_and_not_its_container() {
    let mac = mac();
    let (runtime, runners) = outside(&mac, true);
    assert_eq!(runtime.image(), "img");
    lives_outside(&runtime, &runners, || mac.tool().put_container("kinhin-1", true)).await;
    let started = mac.lines().iter().any(|line| line.starts_with("run "));
    assert!(!started, "a container without a step");
    let plan = OutsidePlan {
        environment: StepEnvironmentKind::AppleContainer,
        image: "img".to_owned(),
        cpus: 4,
        memory_gb: 8,
        disk_gb: Some(2),
        reserve_disk_gb: 20,
        boot_timeout: Duration::from_secs(30),
        tool: mac.settings.binary.clone().unwrap(),
        tart_home: None,
        platform: Some(LinuxPlatform::Arm64.into()),
        sandbox: None,
    };
    assert_eq!(runners.plans(), [plan]);
}

#[tokio::test]
async fn nothing_starts_where_a_step_could_not_run() {
    let keeps = "kinhin-1 keeps its runner outside the VM: ";
    let why = async |runtime: AppleContainerRuntime| {
        let error = provision(&runtime, &outside_route()).await.unwrap_err();
        error.to_string()
    };
    let mac = mac();
    for runtime in [mac.runtime(), outside(&mac, false).0] {
        let unserved = "kinhin runs strict Bitbucket steps in Apple containers only once that has passed a live run \
                        against Bitbucket";
        assert_eq!(why(runtime).await, format!("{keeps}{unserved}"));
    }
    let (runtime, runners) = outside(&mac, true);
    runners.lacks("the runner is not there");
    assert_eq!(why(runtime).await, format!("{keeps}the runner is not there"));
    // No image, or nobody says which there are.
    let bare = Mac::new();
    let missing = format!("{keeps}there is no container image 'img': kinhin image prepare");
    assert_eq!(why(outside(&bare, true).0).await, missing);
    bare.tool().always("image list", failure("no service"));
    assert!(why(outside(&bare, true).0).await.contains("listing images"));

    let elsewhere = RepoRoute {
        container_pool: Some("gone".to_owned()),
        ..outside_route()
    };
    let error = provision(&outside(&mac, true).0, &elsewhere).await.unwrap_err();
    assert!(matches!(provider(&error), Error::NoSuchPool(_)));
    let mut without = Mac::new();
    without.settings.binary = Some("/no/container".into());
    assert!(
        why(outside(&without, true).0)
            .await
            .contains("Apple container is not installed")
    );
}

/// What a strict container cannot have, the container of a step cannot either.
#[tokio::test]
async fn a_pool_that_would_widen_a_step_is_refused() {
    let mut mac = mac();
    mac.settings.default_pool = ApplePool {
        docker: true,
        ..mac.settings.default_pool
    };
    let (runtime, runners) = outside(&mac, true);
    let error = provision(&runtime, &outside_route()).await.unwrap_err();
    assert!(matches!(provider(&error), Error::StrictRefused(_)));
    let cancel = CancellationToken::new();
    let error = runtime.provision_step(&id("kinhin-1"), &[], &cancel).await.unwrap_err();
    assert!(matches!(provider(&error), Error::StrictRefused(_)));
    assert_eq!((mac.lines(), runners.events()), (Vec::new(), Vec::new()));
}

#[tokio::test]
async fn nothing_starts_while_the_containers_are_elsewhere() {
    let mut mac = mac();
    mac.settings.app_root = Some("/Volumes/away/container".into());
    let error = provision(&outside(&mac, true).0, &outside_route()).await.unwrap_err();
    assert!(error.to_string().contains("/Volumes/away"), "{error}");

    // The disk is there, but the service keeps its containers on another one.
    mac.settings.app_root = Some(mac.bench.disk.path().to_path_buf());
    let other = r#"{"status": "running", "paths": {"appRoot": "/Volumes/other"}}"#;
    mac.tool().always("--format json", ok(other));
    let error = provision(&outside(&mac, true).0, &outside_route()).await.unwrap_err();
    assert!(error.to_string().contains("the app root /Volumes/other"), "{error}");
}

#[tokio::test]
async fn a_step_gets_a_strict_container_with_its_folders() {
    let mac = mac();
    let volumes = ["/a b/build:/Volumes/My Shared Files/build".to_owned()];
    let cancel = CancellationToken::new();
    let step = mac.runtime();
    step.provision_step(&id("kinhin-1"), &volumes, &cancel).await.unwrap();
    let calls = mac.tool().calls();
    let run = calls.iter().find(|call| call.arguments[0] == "run").unwrap();
    for flags in [" --cap-drop ALL ", " --network ", " --init-image "] {
        assert!(run.line().contains(flags), "{}", run.line());
    }
    let end = ["--volume", &volumes[0], "--rm", "img", "/bin/bash", "-lc"];
    assert_eq!(run.arguments[run.arguments.len() - 7..run.arguments.len() - 1], end);
    assert!(calls.last().unwrap().line().contains("kinhin-firewall-holds"));
    assert_eq!(mac.tool().networks().len(), 1);
    // Nothing of a step is left for the next.
    step.provision_step(&id("kinhin-1"), &[], &cancel).await.unwrap_err();
    step.teardown(&id("kinhin-1")).await.unwrap();
    assert_eq!(
        (mac.tool().containers(), mac.tool().networks()),
        (Vec::new(), Vec::new())
    );
}

#[tokio::test]
async fn a_step_whose_firewall_does_not_hold_is_gone() {
    let mac = mac();
    mac.tool()
        .next("kinhin-firewall-holds", [Answer::Result(failure("reachable"))]);
    let cancel = CancellationToken::new();
    let started = mac.runtime().provision_step(&id("kinhin-1"), &[], &cancel).await;
    started.unwrap_err();
    assert_eq!(
        (mac.tool().containers(), mac.tool().networks()),
        (Vec::new(), Vec::new())
    );
    let mut without = Mac::new();
    without.settings.binary = Some("/no/container".into());
    let started = without.runtime().provision_step(&id("kinhin-1"), &[], &cancel).await;
    started.unwrap_err();
}
