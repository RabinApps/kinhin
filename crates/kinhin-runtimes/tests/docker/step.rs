//! `DockerStepEnvironmentTests`, as far as they are about the container.

use kinhin_domain::HostOs;
use tokio_util::sync::CancellationToken;

use crate::fake::failure;
use crate::{Bench, id};

#[tokio::test]
async fn a_step_gets_a_strict_container_with_its_folders() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    assert_eq!(runtime.image(), "img");
    let mounts = ["type=bind,source=/a b,target=/c".to_owned()];
    let cancel = CancellationToken::new();
    runtime.provision_step(&id("kinhin-1"), &mounts, &cancel).await.unwrap();
    let calls = bench.docker.calls();
    let run = &calls[0].arguments;
    assert!(
        calls[0].line().contains(" --cap-drop ALL ") && calls[0].line().contains(" --security-opt no-new-privileges ")
    );
    let end = ["--mount", &mounts[0], "--rm", "img", "/bin/bash", "-lc"];
    assert_eq!(run[run.len() - 7..run.len() - 1], end);
    // The same firewall as for a runner.
    assert_eq!(bench.docker.verbs(), ["run", "image", "build", "run", "exec"]);
}

#[tokio::test]
async fn a_step_starts_nothing_that_is_not_held_in() {
    let cancel = CancellationToken::new();
    let mac = Bench::new(HostOs::MacOs);
    mac.runtime()
        .provision_step(&id("kinhin-1"), &[], &cancel)
        .await
        .unwrap_err();
    assert!(mac.docker.calls().is_empty());

    let mut bench = Bench::new(HostOs::Linux);
    bench.docker.always("run --detach", failure("the name is in use"));
    let error = bench
        .runtime()
        .provision_step(&id("kinhin-1"), &[], &cancel)
        .await
        .unwrap_err();
    assert!(
        error.to_string().contains("starting a step's container from img"),
        "{error}"
    );
    bench.settings.binary = Some(bench.disk.path().join("missing"));
    bench
        .runtime()
        .provision_step(&id("kinhin-1"), &[], &cancel)
        .await
        .unwrap_err();

    let cancelled = CancellationToken::new();
    cancelled.cancel();
    let bench = Bench::new(HostOs::Linux);
    bench
        .runtime()
        .provision_step(&id("kinhin-1"), &[], &cancelled)
        .await
        .unwrap_err();

    let bench = Bench::new(HostOs::Linux);
    bench.docker.always("exec kinhin-1", failure("reachable"));
    bench
        .runtime()
        .provision_step(&id("kinhin-1"), &[], &cancel)
        .await
        .unwrap_err();
    assert!(bench.docker.containers().is_empty());
}
