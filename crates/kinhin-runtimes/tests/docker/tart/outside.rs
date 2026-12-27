//! `TartOutsideInstanceTests`, and `TartStepEnvironmentTests` as far as they are about the VM.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{RepoRoute, Runtime, RuntimeError, StepEnvironmentKind};
use kinhin_runtimes::{Error, OutsidePlan, TartRuntime};
use tokio_util::sync::CancellationToken;

use super::{HOST_KEY, IMAGE, Mac};
use crate::fake::{Answer, failure};
use crate::outside::{FakeOutside, lives_outside, outside_route, steps};
use crate::{id, provider};

fn outside(mac: &Mac, is_served: bool) -> (TartRuntime, Arc<FakeOutside>) {
    let (steps, runners) = steps(is_served);
    (mac.runtime().with_outside(steps), runners)
}

async fn provision(runtime: &TartRuntime, route: &RepoRoute) -> Result<(), RuntimeError> {
    let cancel = CancellationToken::new();
    runtime.provision(&id("kinhin-1"), route, &cancel).await
}

#[tokio::test]
async fn an_instance_is_its_helper_and_not_its_vm() {
    let mut mac = Mac::new();
    let home = mac.bench.disk.path().join("tart");
    std::fs::create_dir(&home).unwrap();
    mac.settings.tart_home = Some(home.clone());
    mac.settings.disk_gb = Some(80);
    let (runtime, runners) = outside(&mac, true);
    lives_outside(&runtime, &runners, || mac.tool().put_container("kinhin-1", true)).await;
    assert_eq!(mac.started(), []);
    let cloned = mac.lines().iter().any(|line| line.starts_with("clone"));
    assert!(!cloned, "a VM without a step");
    let plan = OutsidePlan {
        environment: StepEnvironmentKind::TartVm,
        image: IMAGE.to_owned(),
        cpus: 4,
        memory_gb: 8,
        disk_gb: Some(80),
        reserve_disk_gb: 20,
        boot_timeout: Duration::from_secs(30),
        tool: mac.settings.binary.clone().unwrap(),
        tart_home: Some(home),
        platform: None,
        sandbox: None,
    };
    assert_eq!(runners.plans(), [plan]);
}

#[tokio::test]
async fn nothing_starts_where_a_step_could_not_run() {
    let keeps = "kinhin-1 keeps its runner outside the VM: ";
    let why = async |runtime: TartRuntime, image: &str| {
        let route = RepoRoute {
            image: image.to_owned(),
            ..outside_route()
        };
        provision(&runtime, &route).await.unwrap_err().to_string()
    };
    let mac = Mac::new();
    for runtime in [mac.runtime(), outside(&mac, false).0] {
        let unserved = "kinhin runs strict Bitbucket steps in Tart VMs only once that has passed a live run against \
                        Bitbucket";
        assert_eq!(why(runtime, IMAGE).await, format!("{keeps}{unserved}"));
    }
    let (runtime, runners) = outside(&mac, true);
    runners.lacks("Softnet is not there");
    assert_eq!(why(runtime, IMAGE).await, format!("{keeps}Softnet is not there"));
    let missing = format!("{keeps}there is no image 'gone': kinhin image prepare");
    assert_eq!(why(outside(&mac, true).0, "gone").await, missing);
    // The clone gets one from a registry.
    let (runtime, runners) = outside(&mac, true);
    let route = RepoRoute {
        image: "ghcr.io/acme/base:1".to_owned(),
        ..outside_route()
    };
    provision(&runtime, &route).await.unwrap();
    assert_eq!(runners.events(), ["prepare kinhin-1"]);

    let cancel = CancellationToken::new();
    cancel.cancel();
    let stopped = runtime.provision(&id("kinhin-1"), &outside_route(), &cancel).await;
    assert!(matches!(stopped, Err(RuntimeError::Cancelled)));
    mac.tool().always("list ", failure("no answer"));
    assert!(why(outside(&mac, true).0, IMAGE).await.contains("no answer"));
    let mut mac = Mac::new();
    mac.settings.tart_home = Some("/Volumes/away/tart".into());
    let error = provision(&outside(&mac, true).0, &outside_route()).await.unwrap_err();
    assert!(error.to_string().contains("/Volumes/away"), "{error}");
    mac.settings.binary = Some("/no/tart".into());
    assert!(
        why(outside(&mac, true).0, IMAGE)
            .await
            .contains("Tart is not installed")
    );
}

#[tokio::test]
async fn a_step_gets_a_sealed_vm_with_its_folders() {
    let mac = Mac::new();
    let (runtime, one, cancel) = (mac.runtime(), id("kinhin-1"), CancellationToken::new());
    runtime.prepare_step(&one, IMAGE, &cancel).await.unwrap();
    assert_eq!(mac.started(), [], "it runs once its folders are known");
    let shares = [("build", "/x y/build"), ("tmp", "/x y/tmp")];
    let shares = shares.map(|(name, folder)| (name.to_owned(), folder.to_owned()));
    let limit = Duration::from_mins(1);
    let address = runtime.start_step(&one, &shares, limit, &cancel).await.unwrap();
    assert_eq!(address.to_string(), "192.168.64.3");
    let arguments = &mac.started()[0].arguments;
    assert!(arguments.contains(&"--net-softnet".to_owned()), "{arguments:?}");
    assert!(
        arguments
            .iter()
            .any(|word| word.starts_with("--net-softnet-block=out @host"))
    );
    let end = ["--dir", "build:/x y/build", "--dir", "tmp:/x y/tmp", "kinhin-1"];
    assert_eq!(arguments[arguments.len() - 5..], end);

    let pin = std::fs::read_to_string(mac.pin("kinhin-1")).unwrap();
    assert_eq!(pin, format!("kinhin-1 {HOST_KEY}\n"));
    let (_, command) = runtime.step_command(&one, address, "uname -s\n", limit).unwrap();
    assert!(command.arguments.contains(&"StrictHostKeyChecking=yes".to_owned()));
    assert_eq!(
        command.arguments[command.arguments.len() - 2..],
        ["admin@192.168.64.3", "bash -s"]
    );
    assert_eq!(command.input.unwrap().expose(), b"uname -s\n");

    // It gets no time to go on writing.
    runtime.remove_step(&one).await.unwrap();
    assert!(mac.lines().contains(&"stop kinhin-1 --timeout 1".to_owned()));
    assert!(!mac.pin("kinhin-1").exists());
    runtime
        .step_command(&one, address, "true", limit)
        .map(drop)
        .unwrap_err();
    runtime.remove_step(&one).await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_step_starts_nothing_that_is_not_held_in() {
    let (one, cancel, limit) = (id("kinhin-1"), CancellationToken::new(), Duration::from_mins(1));
    let mac = Mac::new();
    let runtime = mac.runtime();
    assert!(
        runtime
            .prepare_step(&one, "gone", &cancel)
            .await
            .unwrap_err()
            .to_string()
            .contains("gone")
    );
    mac.tool().next("list --format", [Answer::Result(failure("no answer"))]);
    mac.runtime().prepare_step(&one, IMAGE, &cancel).await.unwrap_err();
    // The key that the VM does not tell is needed.
    runtime.prepare_step(&one, IMAGE, &cancel).await.unwrap();
    mac.tool().always("ssh-keygen -A", failure("no guest agent"));
    let error = runtime.start_step(&one, &[], limit, &cancel).await.unwrap_err();
    assert!(matches!(provider(&error), Error::HostKey { .. }), "{error}");

    let mut mac = Mac::new();
    mac.bench.host.path = None;
    let error = mac.runtime().start_step(&one, &[], limit, &cancel).await.unwrap_err();
    assert!(matches!(provider(&error), Error::SoftnetMissing(_)), "{error}");
    mac.settings.binary = Some("/no/tart".into());
    mac.runtime().start_step(&one, &[], limit, &cancel).await.unwrap_err();
    let mac = Mac::new();
    mac.plan([super::Run::Missing]);
    mac.runtime().start_step(&one, &[], limit, &cancel).await.unwrap_err();
}
