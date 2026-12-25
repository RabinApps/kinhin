//! The conformance suite against the Docker daemon of this machine. It needs a daemon with Linux containers and pulls a
//! small image, so it only runs when asked to:
//!
//! ```text
//! cargo test -p kinhin-runtimes --test docker -- --ignored --skip apple --skip tart
//! ```

use std::env;
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{
    BuildKind, HostArch, HostOs, InstanceId, InstanceNaming, InstanceState, IsolationMode, LinuxPlatform, Runtime,
    RuntimeError, Secret, Timestamp,
};
use kinhin_runtimes::{DockerRuntime, DockerSettings, Host, system_interfaces};
use kinhin_testkit::runtime::conformance::{Subject, check_lifecycle};
use tokio_util::sync::CancellationToken;

use crate::{route, services};

/// Debian has the `/bin/bash` that runner images have.
const IMAGE: &str = "debian:stable-slim";

const fn host_os() -> HostOs {
    if cfg!(target_os = "macos") {
        HostOs::MacOs
    } else if cfg!(windows) {
        HostOs::Windows
    } else {
        HostOs::Linux
    }
}

/// Containers of this test only: never the prefix of a fleet.
pub fn naming() -> InstanceNaming {
    InstanceNaming::resolve(Some("krtlive-"), BuildKind::Debug).unwrap()
}

fn runtime() -> DockerRuntime {
    let arch = if cfg!(target_arch = "aarch64") {
        HostArch::Arm64
    } else {
        HostArch::X86_64
    };
    let settings = DockerSettings {
        cpus: 1,
        memory_gb: 1,
        ..DockerSettings::new(IMAGE, LinuxPlatform::native(arch))
    };
    let host = Host {
        os: host_os(),
        home: env::home_dir().unwrap_or_default(),
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let runner = Arc::new(SystemRunner::new(Reach::Process));
    DockerRuntime::new(settings, naming(), host, services(runner))
}

/// Two names no other run has.
pub fn new_ids() -> [InstanceId; 2] {
    let since_1970 = SystemTime::UNIX_EPOCH.elapsed().unwrap();
    let now = Timestamp::from_unix_seconds(since_1970.as_secs_f64()).unwrap();
    [0, 1].map(|n| naming().mint(now, since_1970.subsec_nanos() ^ std::process::id() ^ n))
}

#[tokio::test]
#[ignore = "needs a Docker daemon"]
async fn the_real_docker_passes_the_conformance_suite() {
    let runtime = runtime();
    let health = runtime.health().await;
    assert!(health.is_ready(), "{health:?}");
    println!("{}", runtime.versions().await.unwrap().unwrap().summary());
    let ids = new_ids();
    let subject = Subject {
        runtime: &runtime,
        route: &route(IsolationMode::Shared),
        ids: [&ids[0], &ids[1]],
    };
    check_lifecycle(&subject).await.unwrap();
}

#[tokio::test]
#[ignore = "needs a Docker daemon"]
async fn a_cancelled_script_ends_at_once_and_a_stopped_container_is_gone() {
    let runtime = runtime();
    let [id, missing] = new_ids();
    let forever = CancellationToken::new();
    let minute = Duration::from_mins(1);
    let route = route(IsolationMode::Shared);
    let used = async {
        runtime.provision(&id, &route, &forever).await?;
        runtime.await_ready(&id, minute, &forever).await?;
        let cancel = CancellationToken::new();
        let sleep = Secret::new("sleep 50".to_owned());
        let (cancelled, ()) = tokio::join!(runtime.exec_registration(&id, None, sleep, minute, &cancel), async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        });
        // Its own process is the container: ending it is what a crash does.
        let kill = Secret::new("kill -KILL -1; kill -TERM 1".to_owned());
        runtime.exec_registration(&id, None, kill, minute, &forever).await?;
        let not_there = Secret::new("true".to_owned());
        let refused = runtime
            .exec_registration(&missing, None, not_there, minute, &forever)
            .await?;
        Ok::<_, RuntimeError>((cancelled, refused))
    };
    let result = used.await;
    let removed = runtime.teardown(&id).await;
    let (cancelled, refused) = result.unwrap();
    assert!(matches!(cancelled, Err(RuntimeError::Cancelled)));
    assert!(refused.stderr.contains("No such container"), "{refused:?}");
    removed.unwrap();
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Gone);
}

/// Builds the firewall's image on first use and leaves it: a kinhin on this machine uses the same one.
#[tokio::test]
#[ignore = "needs a Docker daemon on Linux, and builds an image"]
async fn a_strict_container_is_held_in() {
    if host_os() != HostOs::Linux {
        return;
    }
    let runtime = runtime();
    let [id, _] = new_ids();
    let provisioned = runtime
        .provision(&id, &route(IsolationMode::Strict), &CancellationToken::new())
        .await;
    let state = runtime.state(&id).await;
    let removed = runtime.teardown(&id).await;
    provisioned.unwrap();
    assert_eq!(state.unwrap(), InstanceState::Running);
    removed.unwrap();
}
