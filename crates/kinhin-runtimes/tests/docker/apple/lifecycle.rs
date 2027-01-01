//! An instance from `container run` to `container delete`, and what it registers with.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_domain::{
    InstanceState, IsolationMode, LinuxPlatform, RegistrationRequest, RepoRoute, Runtime, RuntimeError, RuntimeHealth,
    RuntimeId, Secret, Timestamp,
};
use kinhin_runtimes::{ApplePool, ContainerStart, Error};
use kinhin_testkit::forge::FakeForge;
use kinhin_testkit::runtime::conformance::{Subject, check_lifecycle, check_unreachable};
use tokio_util::sync::CancellationToken;

use super::Mac;
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route, sized};

const DOWN: &str = "Error: interrupted: XPC connection error: Connection invalid";

async fn provision(mac: &Mac, name: &str, route: &RepoRoute) -> Result<(), RuntimeError> {
    mac.runtime()
        .provision(&id(name), route, &CancellationToken::new())
        .await
}

#[tokio::test(start_paused = true)]
async fn it_passes_the_conformance_suite() {
    let mac = Mac::new();
    let (runtime, route) = (mac.runtime(), route(IsolationMode::Shared));
    assert_eq!(runtime.id(), RuntimeId::AppleContainer);
    let ids = [&id("kinhin-a"), &id("kinhin-b")];
    let subject = Subject {
        runtime: &runtime,
        route: &route,
        ids,
    };
    check_lifecycle(&subject).await.unwrap();
    assert_eq!(mac.tool().containers(), [""; 0]);
}

#[tokio::test(start_paused = true)]
async fn it_never_mistakes_an_unreachable_service_for_an_empty_one() {
    let (down, missing, mut uninstalled) = (Mac::new(), Mac::new(), Mac::new());
    down.tool().always("", failure(DOWN));
    missing.tool().next("", (0..20).map(|_| Answer::Missing));
    uninstalled.settings.binary = Some(uninstalled.bench.disk.path().join("nothing-here"));
    for mac in [&down, &missing, &uninstalled] {
        let ids = [&id("kinhin-a"), &id("kinhin-b")];
        let subject = Subject {
            runtime: &mac.runtime(),
            route: &route(IsolationMode::Shared),
            ids,
        };
        check_unreachable(&subject).await.unwrap();
    }
    let error = down.runtime().existing_instance_ids().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        format!("container: listing containers failed: {DOWN}")
    );
    let runtime = uninstalled.runtime();
    let error = runtime.existing_instance_ids().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "Apple container is not installed (container was not found)."
    );
    let (id, cancel, minute) = (id("kinhin-a"), CancellationToken::new(), Duration::from_mins(1));
    let script = Secret::new("true".to_owned());
    assert!(
        runtime
            .exec_registration(&id, None, script, minute, &cancel)
            .await
            .is_err()
    );
    let streamed = runtime.stream_exec(&id, None, "true", minute, &cancel, &|_: &str| {});
    assert!(streamed.await.is_err());
    let now = Timestamp::parse_iso8601("2026-02-01T00:00:00Z").unwrap();
    assert!(runtime.sweep_leftovers(minute, now).await.is_err());
}

/// What the service says about where it keeps everything.
fn says_root(mac: &Mac, answer: &str) {
    mac.tool().always("--format json", ok(answer));
}

fn root_of(path: &std::path::Path) -> String {
    serde_json::json!({"status": "running", "paths": {"appRoot": path}}).to_string()
}

/// `AppleContainerStorageTests`: everything is on the disk that the config names, or nothing starts.
#[tokio::test(start_paused = true)]
async fn its_folder_can_be_on_another_disk() {
    let route = route(IsolationMode::Shared);
    let mut mac = Mac::new();
    let root = mac.bench.disk.path().join("big disk");
    std::fs::create_dir_all(root.join("kernels")).unwrap();
    std::fs::write(root.join("kernels").join("vmlinux"), "").unwrap();
    assert!(!mac.runtime().has_kernel());
    mac.settings.app_root = Some(root.clone());
    assert!(mac.runtime().has_kernel());

    // An older command that does not say it counts as good.
    for answer in [root_of(&root), "apiserver is running".to_owned()] {
        let good = Mac {
            settings: mac.settings.clone(),
            ..Mac::new()
        };
        says_root(&good, &answer);
        assert_eq!(good.runtime().health().await, RuntimeHealth::Ready);
        provision(&good, "kinhin-a", &route).await.unwrap();
    }

    let elsewhere = Mac::new();
    let other = elsewhere.bench.disk.path().join("other");
    says_root(&elsewhere, &root_of(&other));
    let elsewhere = Mac {
        settings: mac.settings.clone(),
        ..elsewhere
    };
    let why = provision(&elsewhere, "kinhin-a", &route).await.unwrap_err().to_string();
    let running = format!("the container system is running with the app root {}", other.display());
    assert!(
        why.contains(&running) && why.contains("run `container system stop`"),
        "{why}"
    );
    assert_eq!(elsewhere.runtime().health().await, RuntimeHealth::Broken(why));
    assert_eq!(elsewhere.tool().containers(), [""; 0]);

    let mut mute = Mac::new();
    mute.settings.app_root = Some(root.clone());
    mute.tool().next("--format json", [Answer::Missing]);
    assert_eq!(mute.runtime().health().await, RuntimeHealth::Ready);
    let log = mute.bench.log.recent(10);
    assert!(
        log.iter()
            .any(|line| line.message.contains("could not read the container system's app root"))
    );

    mute.tool().always("system status", failure("not running"));
    let RuntimeHealth::Broken(why) = mute.runtime().health().await else {
        panic!("it does not run");
    };
    assert!(
        why.contains("start it with: container system start --app-root '"),
        "{why}"
    );
}

#[tokio::test(start_paused = true)]
async fn nothing_starts_while_its_disk_is_away() {
    let mut mac = Mac::new();
    mac.settings.app_root = Some("/Volumes/kinhin-test-away/container".into());
    let error = provision(&mac, "kinhin-a", &route(IsolationMode::Shared))
        .await
        .unwrap_err();
    let why = error.to_string();
    assert!(
        why.contains("the volume /Volumes/kinhin-test-away is not mounted"),
        "{why}"
    );
    assert_eq!(mac.runtime().health().await, RuntimeHealth::Broken(why));
    assert_eq!(mac.lines(), [""; 0]);
}

#[test]
fn the_start_names_the_folder() {
    let start = |root: Option<&str>| ContainerStart::new(root.map(std::path::Path::new));
    assert_eq!(start(None).line, "container system start --enable-kernel-install");
    let own = start(Some("/Volumes/Big Disk/container"));
    assert_eq!(own.words[3..5], ["--app-root", "/Volumes/Big Disk/container"]);
    assert_eq!(
        own.line,
        "container system start --app-root '/Volumes/Big Disk/container' --enable-kernel-install"
    );
}

#[tokio::test(start_paused = true)]
async fn waiting_asks_until_the_container_runs() {
    let mac = Mac::new();
    mac.tool().put_container("kinhin-a", true);
    mac.tool().next("list", [Answer::Result(ok(""))]);
    let (runtime, id, cancel) = (mac.runtime(), id("kinhin-a"), CancellationToken::new());
    let wait = Duration::from_secs(5);
    assert_eq!(runtime.await_ready(&id, wait, &cancel).await.unwrap(), None);
    assert_eq!(mac.lines(), ["list --quiet"; 2]);

    mac.tool().always("list", ok(""));
    let error = runtime.await_ready(&id, wait, &cancel).await.unwrap_err();
    assert!(matches!(provider(&error), Error::NotReady(_)));
    cancel.cancel();
    assert!(runtime.await_ready(&id, wait, &cancel).await.is_err());

    let (cancel, minute) = (CancellationToken::new(), Duration::from_mins(1));
    let (result, ()) = tokio::join!(runtime.await_ready(&id, minute, &cancel), async {
        tokio::time::sleep(Duration::from_millis(500)).await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(RuntimeError::Cancelled)));
    mac.tool().next("list", [Answer::Missing]);
    mac.tool().next("exec", [Answer::Missing]);
    let streamed = runtime.stream_exec(&id, None, "true", minute, &cancel, &|_: &str| {});
    assert!(streamed.await.is_err());
}

// AppleContainerRuntimeTests: testHealthMissing, testHealthBroken and testHealthReady
#[tokio::test]
async fn health_says_what_to_do() {
    let mut mac = Mac::new();
    assert_eq!(mac.runtime().health().await, RuntimeHealth::Ready);
    assert_eq!(mac.lines(), ["system status"]);
    let broken = "the container system service is not running — start it with: container system start";
    let broken = RuntimeHealth::Broken(broken.to_owned());
    mac.tool()
        .next("system status", [Answer::Result(failure(DOWN)), Answer::Missing]);
    assert_eq!(mac.runtime().health().await, broken);
    assert_eq!(mac.runtime().health().await, broken);
    let logged = mac.bench.logged();
    assert!(
        logged[0].starts_with("container: system status probe failed: "),
        "{logged:?}"
    );
    mac.settings.binary = Some(mac.bench.disk.path().join("nothing-here"));
    let missing = RuntimeHealth::Missing {
        tool: "apple container".to_owned(),
        fix: "brew install container && container system start --enable-kernel-install".to_owned(),
    };
    assert_eq!(mac.runtime().health().await, missing);
}

#[tokio::test]
async fn a_new_instance_is_looked_for_and_then_run_and_an_old_one_started() {
    let mac = Mac::new();
    let shared = route(IsolationMode::Shared);
    provision(&mac, "kinhin-abc", &shared).await.unwrap();
    assert_eq!(
        mac.lines(),
        [
            "list --all --quiet",
            "run --detach --name kinhin-abc --cpus 4 --memory 8192M --rm img /bin/bash -lc"
        ]
    );
    let logged = mac.bench.logged();
    assert_eq!(logged, ["kinhin-abc: starting Linux container from img (4 vCPU, 8 GB)"]);
    // The recovery.
    provision(&mac, "kinhin-abc", &shared).await.unwrap();
    assert_eq!(mac.lines()[2..], ["list --all --quiet", "start kinhin-abc"]);

    for (command, message) in [
        ("start", "container: starting container kinhin-abc failed: no kernel"),
        ("run", "container: starting a container from img failed: no kernel"),
    ] {
        mac.tool().next(command, [Answer::Result(failure("no kernel"))]);
        let error = provision(&mac, "kinhin-abc", &shared).await.unwrap_err();
        assert_eq!(error.to_string(), message);
        mac.runtime().teardown(&id("kinhin-abc")).await.unwrap();
    }
    for command in ["list", "start"] {
        mac.tool().put_container("kinhin-abc", false);
        mac.tool().next(command, [Answer::Missing]);
        assert!(provision(&mac, "kinhin-abc", &shared).await.is_err(), "{command}");
    }
}

/// `ContainerPoolsEngineTests` for the runtime: each named pool has its own image and size.
#[tokio::test]
async fn a_route_picks_its_pool() {
    let mut mac = Mac::new();
    let large = ApplePool {
        cpus: 8,
        ..ApplePool::new("big", LinuxPlatform::Amd64)
    };
    mac.settings.named_pools = [
        ("large".to_owned(), large),
        ("small".to_owned(), mac.settings.default_pool.clone()),
    ]
    .into();
    let in_pool = |name: &str| RepoRoute {
        container_pool: Some(name.to_owned()),
        ..route(IsolationMode::Shared)
    };
    provision(&mac, "kinhin-a", &in_pool("large")).await.unwrap();

    assert_eq!(
        mac.lines()[1],
        "run --detach --name kinhin-a --cpus 8 --memory 8192M --platform linux/amd64 --rm big /bin/bash -lc"
    );
    let logged = mac.bench.logged();
    assert_eq!(
        logged,
        ["kinhin-a: starting Linux container from big (8 vCPU, 8 GB, linux/amd64)"]
    );
    // The size that a job asked for comes before the pool's.
    provision(&mac, "kinhin-b", &sized(in_pool("large"))).await.unwrap();
    assert_eq!(
        mac.lines().last().unwrap(),
        "run --detach --name kinhin-b --cpus 6 --memory 12288M --platform linux/amd64 --rm big /bin/bash -lc"
    );
    let error = provision(&mac, "kinhin-b", &in_pool("gone")).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "container: there is no pool \"gone\", as after a change of the config"
    );

    // ContainerPoolsEngineTests.testAPoolWithAnUnbuiltImageIsSkipped
    mac.tool().always("image list", ok("img:latest\nother\n"));
    assert_eq!(
        mac.runtime().pools_without_image().await.unwrap(),
        BTreeSet::from(["large".to_owned()])
    );
    let plain = Mac::new();
    assert_eq!(plain.runtime().pools_without_image().await.unwrap(), BTreeSet::new());
    assert_eq!(plain.lines().len(), 0);
    let mut down = Mac::new();
    down.settings.named_pools.clone_from(&mac.settings.named_pools);
    down.tool().always("image list", failure(DOWN));
    assert_eq!(
        down.runtime().pools_without_image().await.unwrap_err().to_string(),
        format!("container: listing images failed: {DOWN}")
    );
}

/// `AppleContainerRuntime.hasInstalledKernel`
#[test]
fn a_kernel_is_found_in_the_folder_of_the_command() {
    let mac = Mac::new();
    assert!(!mac.runtime().has_kernel());
    let kernels = mac
        .bench
        .host
        .home
        .join("Library/Application Support/com.apple.container/kernels");
    std::fs::create_dir_all(&kernels).unwrap();
    std::fs::write(kernels.join(".DS_Store"), "").unwrap();
    assert!(!mac.runtime().has_kernel(), "only the Finder was there");
    std::fs::write(kernels.join("default.kernel-arm64"), "").unwrap();
    assert!(mac.runtime().has_kernel());
}

#[tokio::test]
async fn what_this_version_cannot_do_is_refused() {
    let mac = Mac::new();
    let cached = RepoRoute {
        cache_mount: true,
        ..route(IsolationMode::Shared)
    };
    let error = provision(&mac, "kinhin-a", &cached).await.unwrap_err();
    assert!(matches!(provider(&error), Error::CacheUnsupported(_)));
    assert_eq!(mac.lines(), ["list --all --quiet"]);
}

/// The script for `route`, of a runtime with `pool`.
async fn script(pool: ApplePool, route: &RepoRoute, forge: &FakeForge) -> Result<String, RuntimeError> {
    let mut mac = Mac::new();
    mac.settings.default_pool = pool;
    let request = RegistrationRequest {
        forge,
        token: &Secret::new("GT".to_owned()),
        runner_tokens: &BTreeMap::new(),
        instance: &id("kinhin-1"),
        runner_count: 1,
        route,
        labels: None,
    };
    let script = mac.runtime().registration_script(request).await?;
    Ok(script.expose().clone())
}

/// AppleContainerDockerTests.testRegistrationStartsDockerdFirst and `ContainerAmd64DockerBuildTests`. The parts themselves
/// are compared with Swift's in `kinhin-bootstrap`.
#[tokio::test]
async fn docker_starts_before_the_runner_registers() {
    use kinhin_bootstrap::container::{DOCKER_BUILDER, DOCKER_DAEMON};
    let (shared, gitea) = (route(IsolationMode::Shared), FakeForge::gitea());
    let pool = |docker, platform| ApplePool {
        docker,
        ..ApplePool::new("img", platform)
    };
    let (arm, amd) = (LinuxPlatform::Arm64, LinuxPlatform::Amd64);
    let plain = script(pool(false, amd), &shared, &gitea).await.unwrap();
    assert!(plain.contains("/opt/gitea-runner/gitea-runner"), "{plain}");
    assert_eq!(
        script(pool(true, arm), &shared, &gitea).await.unwrap(),
        format!("{DOCKER_DAEMON}\n\n{plain}")
    );
    assert_eq!(
        script(pool(true, amd), &shared, &gitea).await.unwrap(),
        format!("{DOCKER_DAEMON}\n\n{DOCKER_BUILDER}\n\n{plain}")
    );

    let outside = RepoRoute {
        outside_runner: true,
        ..shared.clone()
    };
    let cached = RepoRoute {
        cache_mount: true,
        ..shared.clone()
    };
    let elsewhere = RepoRoute {
        container_pool: Some("gone".to_owned()),
        ..shared.clone()
    };
    for (route, forge, problem) in [
        (&outside, &gitea, "it needs the credential of one runner"),
        (&cached, &gitea, "share_cache is on"),
        (&elsewhere, &gitea, "there is no pool"),
        (&shared, &FakeForge::gitlab(), "no GitLab runner token"),
    ] {
        let error = script(pool(false, arm), route, forge).await.unwrap_err();
        assert!(error.to_string().contains(problem), "{error}");
    }
}

#[tokio::test]
async fn removing_what_cannot_be_removed_is_an_error() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let id = id("kinhin-a");
    runtime.teardown(&id).await.unwrap();
    assert_eq!(mac.lines(), ["delete --force kinhin-a", "network list --format json"]);
    mac.tool()
        .next("delete", [Answer::Result(failure("busy")), Answer::Missing]);
    let error = runtime.teardown(&id).await.unwrap_err();
    assert_eq!(error.to_string(), "container: removing container kinhin-a failed: busy");
    assert!(runtime.teardown(&id).await.is_err());
    mac.tool().put_container("kinhin-a", false);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Stopped);
}

#[tokio::test]
async fn the_command_says_what_its_virtual_machines_start_with() {
    let mut mac = Mac::new();
    let cancel = CancellationToken::new();
    assert_eq!(mac.runtime().init_image(&cancel).await.unwrap(), super::VMINIT);
    mac.settings.binary = Some(mac.bench.disk.path().join("nothing-here"));
    assert!(mac.runtime().init_image(&cancel).await.is_err());
}
