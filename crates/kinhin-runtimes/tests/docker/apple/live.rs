//! The Apple container runtime over the real `container` of a Mac. `scripts/rust/container-test.sh` runs it.

use std::env;
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{
    HostOs, InstanceId, InstanceState, IsolationMode, LinuxPlatform, Runtime, RuntimeError, Secret, Timestamp,
};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings, Host, system_interfaces};
use kinhin_testkit::runtime::conformance::{Subject, check_lifecycle};
use tokio_util::sync::CancellationToken;

use crate::live::{naming, new_ids};
use crate::{route, services};

/// The image that the script gets, with the `/bin/bash` that runner images have.
fn image() -> String {
    env::var("KINHIN_CONTAINER_IMAGE").unwrap()
}

fn runtime(pool: ApplePool) -> AppleContainerRuntime {
    let host = Host {
        os: HostOs::MacOs,
        home: env::home_dir().unwrap(),
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let runner = Arc::new(SystemRunner::new(Reach::Process));
    AppleContainerRuntime::new(AppleSettings::new(pool), naming(), host, services(runner))
}

fn pool() -> ApplePool {
    ApplePool {
        cpus: 1,
        memory_gb: 2,
        ..ApplePool::new(image(), LinuxPlatform::Arm64)
    }
}

/// Runs `script` in `id` and returns what it printed.
async fn say(runtime: &dyn Runtime, id: &InstanceId, script: &str) -> Result<String, RuntimeError> {
    let script = Secret::new(script.to_owned());
    let minute = Duration::from_mins(1);
    let result = runtime
        .exec_registration(id, None, script, minute, &CancellationToken::new())
        .await?;
    Ok(format!("{}{}", result.stdout, result.stderr))
}

#[tokio::test]
#[ignore = "needs Apple's container"]
async fn the_real_container_passes_the_conformance_suite() {
    let runtime = runtime(pool());
    let health = runtime.health().await;
    assert!(health.is_ready(), "{health:?}");
    assert!(runtime.has_kernel());
    let (image, nobody) = (image(), "krtlive-no-such-image");
    assert_eq!(runtime.missing_images(&[&image, nobody]).await.unwrap(), [nobody]);
    let ids = new_ids();
    let subject = Subject {
        runtime: &runtime,
        route: &route(IsolationMode::Shared),
        ids: [&ids[0], &ids[1]],
    };
    check_lifecycle(&subject).await.unwrap();
}

/// The provisioning itself checks the firewall from inside and the capabilities, so that it succeeds is most of the test.
/// Afterwards neither the container nor its network is there.
#[tokio::test]
#[ignore = "needs Apple's container, and builds an init image"]
async fn a_strict_container_is_held_in_and_leaves_nothing() {
    let runtime = runtime(pool());
    let cancel = CancellationToken::new();
    let [id, _] = new_ids();
    let used = async {
        runtime.provision(&id, &route(IsolationMode::Strict), &cancel).await?;
        runtime.await_ready(&id, Duration::from_mins(1), &cancel).await?;
        let state = runtime.state(&id).await?;
        let usage = runtime.usage(&cancel).await?;
        let kernel = say(&runtime, &id, "cat /proc/cmdline; grep CapEff /proc/self/status").await?;
        Ok::<_, RuntimeError>((state, usage, kernel))
    };
    let used = used.await;
    let removed = runtime.teardown(&id).await;
    let (state, usage, kernel) = used.unwrap();
    println!("{kernel}");
    assert_eq!(state, InstanceState::Running);
    assert!(usage[&id].memory_used_mb.is_some(), "{usage:?}");
    removed.unwrap();
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Gone);
    let since_1970 = SystemTime::UNIX_EPOCH.elapsed().unwrap();
    let now = Timestamp::from_unix_seconds(since_1970.as_secs_f64()).unwrap();
    runtime.sweep_leftovers(Duration::ZERO, now).await.unwrap();
}

/// What would let more out is refused before anything starts.
#[tokio::test]
#[ignore = "needs Apple's container"]
async fn a_wider_strict_container_does_not_start() {
    let docker = ApplePool { docker: true, ..pool() };
    let flags = ApplePool {
        flags: vec!["--cap-add".to_owned(), "ALL".to_owned()],
        ..pool()
    };
    for pool in [docker, flags] {
        let runtime = runtime(pool);
        let [id, _] = new_ids();
        let started = runtime
            .provision(&id, &route(IsolationMode::Strict), &CancellationToken::new())
            .await;
        let state = runtime.state(&id).await;
        runtime.teardown(&id).await.unwrap();
        println!("{}", started.unwrap_err());
        assert_eq!(state.unwrap(), InstanceState::Gone);
    }
}
