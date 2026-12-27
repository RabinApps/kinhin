//! `OutsideRunningTests`: the outside runners as the runtimes know them.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{LinuxPlatform, RuntimeError, Secret, StepEnvironmentKind};
use kinhin_outside::linux::running::InstalledRunners;
use kinhin_outside::spec::Spec;
use kinhin_runtimes::{ContainerSandbox, OutsidePlan, OutsideRunning as _};
use tokio_util::sync::CancellationToken;

use super::control::{Bench, UP, other};
use crate::{bundle, instance};

fn plan() -> OutsidePlan {
    OutsidePlan {
        image: "ci".to_owned(),
        cpus: 2,
        memory_gb: 4,
        disk_gb: Some(30),
        reserve_disk_gb: 20,
        boot_timeout: Duration::from_secs(90),
        environment: StepEnvironmentKind::Docker,
        tool: PathBuf::from("/usr/bin/docker"),
        tart_home: None,
        platform: Some(LinuxPlatform::Amd64.into()),
        sandbox: Some(ContainerSandbox::GVisor),
    }
}

fn installed(bench: &Bench) -> InstalledRunners {
    InstalledRunners {
        runners: bench.runners.clone(),
        find: Arc::new(|_| None),
        program: PathBuf::from("/opt/runner"),
    }
}

#[tokio::test]
async fn an_instance_is_made_run_and_removed() {
    let bench = Bench::new(UP);
    let runners = installed(&bench);
    let (id, cancel) = (instance(), CancellationToken::new());
    runners.prepare(&id, &plan()).await.unwrap();
    let expected = Spec {
        id: "kinhin-1-ab".to_owned(),
        image: "ci".to_owned(),
        cpu: 2,
        memory_mb: 4096,
        disk_gb: Some(30),
        reserve_disk_gb: Some(20),
        boot_timeout: 90,
        program: "/opt/runner".to_owned(),
        environment: Some(StepEnvironmentKind::Docker),
        container_path: Some("/usr/bin/docker".to_owned()),
        platform: Some("linux/amd64".to_owned()),
        container_runtime: Some("runsc".to_owned()),
    };
    assert_eq!(bench.runners.spec(&id), Some(expected));
    assert!(runners.owns(&id) && !runners.owns(&other()));
    assert_eq!(runners.existing().await.unwrap(), [instance()]);
    assert!(!runners.is_running(&id).await);

    let secret = Secret::new(bundle());
    runners.start(&id, "runner-1", &secret, &cancel).await.unwrap();
    assert!(runners.is_running(&id).await);
    assert_eq!(runners.log(&id, "runner-1").await.unwrap(), None);
    let why = runners.start(&id, "runner-1", &secret, &cancel).await.unwrap_err();
    assert!(why.to_string().ends_with("its helper runs already"), "{why}");
    runners.stop(&id).await;
    assert!(!runners.is_running(&id).await);

    // Asked for, and no failure.
    cancel.cancel();
    let ended = runners.start(&id, "runner-1", &secret, &cancel).await.unwrap_err();
    assert!(matches!(ended, RuntimeError::Cancelled), "{ended}");
    runners.remove_folder(&id).await.unwrap();
    assert_eq!(runners.existing().await.unwrap(), []);
}

#[tokio::test]
async fn what_cannot_be_read_is_an_error() {
    let bench = Bench::new(UP);
    let runners = installed(&bench);
    fs::create_dir_all(bench.path("runner-1/runner.log")).unwrap();
    runners.log(&instance(), "runner-1").await.unwrap_err();
    fs::remove_dir_all(&bench.runners.base).unwrap();
    fs::write(&bench.runners.base, "").unwrap();
    runners.existing().await.unwrap_err();
    runners.prepare(&instance(), &plan()).await.unwrap_err();
}

#[tokio::test]
async fn the_machine_is_asked_for_what_is_missing() {
    let bench = Bench::new(UP);
    let why = installed(&bench).missing_prerequisite().await.unwrap();
    assert!(why.starts_with("the docker CLI is not installed"), "{why}");
}
