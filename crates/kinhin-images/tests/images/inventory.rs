//! `ImageInventoryTests`, `ImageDeletePlanTests` and `ImagePrunePlanTests` in Swift.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_domain::{InstanceNaming, RuntimeId, ToolchainsConfig};
use kinhin_images::{
    DockerBake, DockerImages, InstalledImage, Refusal, RunnerFeeds, Workbench, plan_deletion, plan_prune,
};
use kinhin_runtimes::firewall_image;
use kinhin_testkit::command::Reply;
use tokio_util::sync::CancellationToken;

use crate::{Bench, bake, gitea, runtime, services};

const IDLE: &str = r#"["/bin/sh","-c","while true; do sleep 3600; done"]"#;

/// A bench whose Docker has images that kinhin made (`ci`, `old`, `used`, `renamed`) and others.
async fn bench() -> Bench {
    let bench = Bench::new();
    for target in ["ci", "old", "used", "renamed"] {
        let order = DockerBake {
            target: target.to_owned(),
            toolchains: Some(ToolchainsConfig {
                specs: Some(vec!["go".to_owned()]),
                ..ToolchainsConfig::default()
            }),
            ..bake()
        };
        bench
            .images
            .prepare(&order, &gitea(), &CancellationToken::new())
            .await
            .unwrap();
    }
    let images = [
        "ci:latest\t1.53GB",
        "old:latest\t2GB",
        "used:latest\t650MB",
        "renamed:latest\t1.2TB",
        "ubuntu:24.04\t0.0GB",
        "mine:1\t2.0GB",
        "kinhin-firewall:0123\t3MB",
        "broken\tline\tx",
        "odd:1\t?",
        "<none>:<none>\t1GB",
        "no columns",
        &format!("{}\t3MB", firewall_image()),
    ];
    bench.docker.on("images", [Reply::says(images.join("\n"))]);
    bench.docker.on(
        "ps",
        [Reply::says(
            "kinhin-a\tused\nother\tsha256:0123\nkinhin-b\tdocker.io/library/used\n",
        )],
    );
    bench.docker.on("renamed:latest", [Reply::says(r#"["bash"]"#)]);
    bench
        .docker
        .on("{{json .Config.Cmd}}", [Reply::says(format!("{IDLE}\n"))]);
    bench
}

async fn installed(bench: &Bench) -> Vec<InstalledImage> {
    let configured = ["ci", "ubuntu:24.04"];
    bench
        .images
        .installed(&configured, &CancellationToken::new())
        .await
        .unwrap()
}

#[tokio::test]
async fn an_image_says_what_it_is_for() {
    let bench = bench().await;
    let installed = installed(&bench).await;
    let sizes: Vec<_> = installed
        .iter()
        .map(|image| (image.name.as_str(), image.size_gb))
        .collect();
    let current = firewall_image();
    assert_eq!(
        sizes,
        [
            ("ci:latest", Some(2)),
            ("old:latest", Some(2)),
            ("used:latest", Some(1)),
            ("renamed:latest", Some(1000)),
            ("ubuntu:24.04", Some(1)),
            ("mine:1", Some(2)),
            ("kinhin-firewall:0123", Some(1)),
            ("broken", None),
            ("odd:1", None),
            (current.as_str(), Some(1)),
        ]
    );
    let expected = InstalledImage {
        runtime: RuntimeId::Docker,
        name: "used:latest".to_owned(),
        size_gb: Some(1),
        is_configured: false,
        is_owned: true,
        is_required: false,
        used_by: vec!["kinhin-a".to_owned(), "kinhin-b".to_owned()],
        toolchains: vec!["go".to_owned()],
    };
    assert_eq!(installed[2], expected);
    let configured = installed.iter().filter(|image| image.is_configured);
    assert_eq!(
        configured.map(|image| image.name.as_str()).collect::<Vec<_>>(),
        ["ci:latest", "ubuntu:24.04"]
    );
}

#[tokio::test]
async fn a_sweep_offers_only_what_kinhin_made_and_nobody_needs() {
    let bench = bench().await;
    let installed = installed(&bench).await;
    let names: Vec<_> = plan_prune(&installed).iter().map(|image| image.name.as_str()).collect();
    assert_eq!(names, ["old:latest", "kinhin-firewall:0123"]);
}

#[tokio::test]
async fn nothing_is_listed_when_nobody_can_tell_what_is_used() {
    for command in ["images", "ps", "{{json .Config.Cmd}}"] {
        let bench = Bench::new();
        bench
            .images
            .prepare(&bake(), &gitea(), &CancellationToken::new())
            .await
            .unwrap();
        bench.docker.on(command, [Reply::Missing]);
        bench.docker.on("images", [Reply::says("ci:latest\t1GB")]);
        let listed = bench.images.installed(&[], &CancellationToken::new()).await;
        assert!(listed.unwrap_err().to_string().starts_with("Failed to launch process"));
    }
    let bench = Bench::new();
    bench.docker.on("ps", [Reply::fails(1, "no daemon")]);
    let error = bench
        .images
        .installed(&[], &CancellationToken::new())
        .await
        .unwrap_err();
    assert_eq!(error.to_string(), "docker: listing containers failed: no daemon");
}

#[tokio::test]
async fn an_image_that_is_named_goes_unless_it_is_used() {
    let bench = bench().await;
    let installed = installed(&bench).await;
    let naming = InstanceNaming::default();
    let plan = |names: &[&str]| {
        let names: Vec<String> = names.iter().map(|name| (*name).to_owned()).collect();
        let planned = plan_deletion(&names, &installed, &naming);
        planned.map(|images| images.into_iter().map(|image| image.name).collect::<Vec<_>>())
    };
    assert_eq!(plan(&["old", "mine:1", "old"]).unwrap(), ["mine:1", "old:latest"]);
    let refusals = plan(&[
        "old",
        "used",
        "kinhin-prepare-tmp-1",
        "kinhin-0a1b2c3d",
        "ubuntu:24",
        "nothing",
        ":",
    ]);
    let refusals = refusals.unwrap_err();
    let texts: Vec<&str> = refusals.iter().map(Refusal::text).collect();
    assert_eq!(
        texts,
        [
            "no installed image named ':' (did you mean: ci:latest, kinhin-firewall:0123, KINHIN, …?) — run `kinhin \
             image list` to see what is installed"
                .replace("KINHIN", &firewall_image()),
            "'kinhin-0a1b2c3d' is a runner VM, not an image — remove it with `kinhin cleanup --vms`".to_owned(),
            "'kinhin-prepare-tmp-1' is the container or VM of an image that is being made, or that was not finished".to_owned(),
            "no installed image named 'nothing' — run `kinhin image list` to see what is installed".to_owned(),
            "no installed image named 'ubuntu:24' (did you mean: ubuntu:24.04?) — run `kinhin image list` to see what is \
             installed"
                .to_owned(),
            "'used' is in use by 2 runner(s): kinhin-a, kinhin-b — stop the fleet first: kinhin stop".to_owned(),
        ]
    );
    assert!(matches!(refusals[0], Refusal::Unknown(_)));
    assert!(matches!(refusals[1], Refusal::NotAnImage(_)));
    assert!(matches!(refusals[5], Refusal::InUse(_)));
}

#[tokio::test]
async fn a_removed_image_is_forgotten_and_one_that_stays_is_not() {
    let bench = bench().await;
    bench.docker.on("used:latest", [Reply::fails(1, "conflict: in use")]);
    bench
        .docker
        .on("old:latest", [Reply::fails(1, "Error: No such image: old")]);
    let names = ["used:latest", "ci:latest", "old:latest", "mine:1"].map(str::to_owned);
    let error = bench
        .images
        .remove(&names, &CancellationToken::new())
        .await
        .unwrap_err();
    assert_eq!(
        error.to_string(),
        "image deletion failed for 1 target(s): docker/used:latest: conflict: in use"
    );
    let left: Vec<_> = bench.baked.all().await.into_iter().map(|record| record.image).collect();
    assert_eq!(left, ["docker:used", "docker:renamed"]);
    bench
        .images
        .remove(&names[1..], &CancellationToken::new())
        .await
        .unwrap();
    bench.docker.on("last", [Reply::Missing]);
    assert!(
        bench
            .images
            .remove(&["last".to_owned()], &CancellationToken::new())
            .await
            .is_err()
    );
}

#[tokio::test]
async fn without_docker_there_is_nothing_to_do() {
    let mut bench = Bench::new();
    let nowhere = PathBuf::from("/nowhere/docker");
    let runtime = runtime(
        services(bench.docker.clone()),
        bench.disk.path().to_path_buf(),
        Some(nowhere),
    );
    let tools = Workbench {
        feeds: RunnerFeeds::default(),
        ..bench.tools.clone()
    };
    bench.images = DockerImages::new(Arc::new(runtime), tools);
    let cancel = CancellationToken::new();
    let expected = "Docker is not installed (docker was not found).";
    assert_eq!(
        bench.images.installed(&[], &cancel).await.unwrap_err().to_string(),
        expected
    );
    assert_eq!(
        bench.images.remove(&[], &cancel).await.unwrap_err().to_string(),
        expected
    );
    let error = bench.images.prepare(&bake(), &gitea(), &cancel).await.unwrap_err();
    assert_eq!(error.to_string(), expected);
}
