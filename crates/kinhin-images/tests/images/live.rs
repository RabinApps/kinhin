//! A bake in the Docker of this machine:
//!
//! ```text
//! KINHIN_LIVE_BASE=ubuntu:24.04 cargo test -p kinhin-images --test images -- --ignored
//! ```
//!
//! It downloads the agents of GitLab and Buildkite, and removes what it made. Behind a proxy the base has to know it, and
//! `KINHIN_LIVE_DOCKER` can name a `docker` command that gives the containers a way there.
//!
//! The second test does the same with Apple's `container` on a Mac. Elsewhere `KINHIN_LIVE_CONTAINER` can name a script that
//! answers `system status` and hands everything else to `docker`: a build has the same arguments there.

use std::collections::BTreeSet;
use std::env;
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Command, CommandRunner as _, Reach, SystemRunner};
use kinhin_core::host::ARCH;
use kinhin_core::os::SystemOs;
use kinhin_domain::{ForgeId, HostOs, InstanceNaming, LinuxPlatform, ToolchainsConfig};
use kinhin_images::{
    AppleBake, AppleImages, BakedImages, BaseImage, DockerBake, DockerImages, RunnerFeeds, Workbench, plan_prune,
};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings, Host};
use tokio_util::sync::CancellationToken;

use crate::{bake, runtime, services};

async fn docker(arguments: &[&str]) -> String {
    ask("docker", arguments).await
}

async fn ask(program: &str, arguments: &[&str]) -> String {
    let command = Command::new(program, arguments.iter().copied());
    let runner = SystemRunner::new(Reach::Process);
    let result = runner.run(&command, &CancellationToken::new()).await.unwrap();
    format!("{}{}", result.stdout, result.stderr).trim().to_owned()
}

#[tokio::test]
#[ignore = "needs a Docker daemon and the internet"]
async fn the_real_docker_makes_an_image_twice_and_removes_it() {
    let disk = tempfile::tempdir().unwrap();
    let home = disk.path().to_path_buf();
    let services = services(Arc::new(SystemRunner::new(Reach::Process)));
    let log = services.log.clone();
    let clock = Arc::new(SystemClock::new());
    let baked = BakedImages::new(&home.join("state"), Arc::new(SystemOs), clock.clone(), log.clone());
    let runtime = Arc::new(runtime(
        services,
        home.clone(),
        env::var_os("KINHIN_LIVE_DOCKER").map(Into::into),
    ));
    std::fs::write(home.join("mine.sh"), "echo made > /made\n").unwrap();
    let feeds = RunnerFeeds::default();
    let tools = Workbench {
        files: Arc::new(SystemOs),
        home,
        clock,
        feeds,
        baked: baked.clone(),
    };
    let images = DockerImages::new(runtime, tools);
    let base = env::var("KINHIN_LIVE_BASE").ok();
    let target = format!("r3live-{}", std::process::id());
    let order = DockerBake {
        base: BaseImage::choose(&[base.as_deref()]),
        target: target.clone(),
        platform: LinuxPlatform::native(ARCH).into(),
        provision_script: Some("~/mine.sh".to_owned()),
        ..bake()
    };
    let forges = BTreeSet::from([ForgeId::GitLab, ForgeId::Buildkite]);
    let cancel = CancellationToken::new();
    let first = images.prepare(&order, &forges, &cancel).await;
    let first_id = docker(&["image", "inspect", "--format", "{{.Id}}", &target]).await;
    let second = images.prepare(&order, &forges, &cancel).await;
    let config = "{{json .Config.Entrypoint}} {{json .Config.Cmd}}";
    let shown = docker(&["image", "inspect", "--format", config, &target]).await;
    let check = "cat /made; kinhin-toolchain list | head -3; gitlab-runner --version | head -1; ls /opt";
    let inside = docker(&["run", "--rm", &target, "bash", "-lc", check]).await;
    let left = docker(&["ps", "--all", "--quiet", "--filter", "name=kinhin-prepare-tmp-"]).await;
    let old = docker(&["image", "inspect", "--format", "{{.Id}}", &first_id]).await;
    let installed = images.installed(&[], &cancel).await.unwrap();
    let offered: Vec<String> = plan_prune(&installed).iter().map(|image| image.name.clone()).collect();
    let full = format!("{target}:latest");
    let removed = images.remove(std::slice::from_ref(&full), &cancel).await;

    for entry in log.recent(100) {
        println!("{}", entry.message);
    }
    println!("{shown}\n{inside}\n{offered:?}\n{:?}", baked.all().await);
    first.unwrap();
    second.unwrap();
    removed.unwrap();
    assert!(inside.starts_with("made\n"));
    assert!(shown.starts_with("null "), "{shown}");
    assert_eq!(left, "");
    assert!(old.to_lowercase().contains("no such image"), "{old}");
    assert!(offered.contains(&full));
}

#[tokio::test]
#[ignore = "needs Apple's container, or a stand-in for it, and the internet"]
async fn the_real_container_makes_an_image_and_names_the_step_that_fails() {
    let disk = tempfile::tempdir().unwrap();
    let (home, state) = (disk.path().to_path_buf(), disk.path().join("state"));
    let services = services(Arc::new(SystemRunner::new(Reach::Process)));
    let (log, clock) = (services.log.clone(), Arc::new(SystemClock::new()));
    let program = env::var("KINHIN_LIVE_CONTAINER").unwrap_or_else(|_| "container".to_owned());
    let tools = Workbench {
        files: Arc::new(SystemOs),
        home: home.clone(),
        clock: clock.clone(),
        feeds: RunnerFeeds::default(),
        baked: BakedImages::new(&state, Arc::new(SystemOs), clock, log.clone()),
    };
    let host = Host {
        os: HostOs::MacOs,
        temporary_directory: home.clone(),
        path: env::var_os("PATH"),
        home: home.clone(),
        files: Arc::new(SystemOs),
        interfaces: || Ok(Vec::new()),
    };
    let settings = AppleSettings {
        binary: env::var_os("KINHIN_LIVE_CONTAINER").map(Into::into),
        ..AppleSettings::new(ApplePool::new("ci", LinuxPlatform::Arm64))
    };
    let runtime = AppleContainerRuntime::new(settings, InstanceNaming::default(), host, services.clone());
    let images = AppleImages::new(Arc::new(runtime), services, tools, state.clone());
    let base = env::var("KINHIN_LIVE_BASE").ok();
    let target = format!("r3live-{}", std::process::id());
    let mut order = AppleBake {
        linux: DockerBake {
            base: BaseImage::choose(&[base.as_deref()]),
            target: target.clone(),
            platform: LinuxPlatform::native(ARCH).into(),
            toolchains: Some(ToolchainsConfig {
                brew: Some(vec!["yamllint".to_owned()]),
                ..ToolchainsConfig::default()
            }),
            provision_script: Some("~/mine.sh".to_owned()),
            ..bake()
        },
        with_docker: true,
    };
    let (forges, cancel) = (BTreeSet::from([ForgeId::GitLab]), CancellationToken::new());
    std::fs::write(home.join("mine.sh"), "echo made > /made\n").unwrap();
    let made = images.prepare(&order, &forges, &cancel).await;
    std::fs::write(home.join("mine.sh"), "echo no luck today >&2; exit 3\n").unwrap();
    let failed = images.prepare(&order, &forges, &cancel).await;
    order.linux.toolchains = Some(ToolchainsConfig {
        specs: Some(vec!["node@0.0.999".to_owned()]),
        ..ToolchainsConfig::default()
    });
    let no_node = images.prepare(&order, &forges, &cancel).await;
    let check = "cat /made; yamllint --version; kinhin-toolchain list | head -3; gitlab-runner --version | head -1; dockerd --version; \
                 ls -A /kinhin-bake";
    let inside = ask(&program, &["run", "--rm", &target, "bash", "-lc", check]).await;
    images.remove(&[target], &cancel).await.unwrap();
    let left: Vec<_> = std::fs::read_dir(state)
        .unwrap()
        .map(|entry| entry.unwrap().file_name())
        .collect();

    for entry in log.recent(100) {
        println!("{}", entry.message);
    }
    println!("{inside}\n{left:?}");
    made.unwrap();
    assert!(inside.starts_with("made\nyamllint "));
    let failed = failed.unwrap_err().to_string();
    assert!(
        failed.ends_with("user provision script failed: no luck today"),
        "{failed}"
    );
    let no_node = no_node.unwrap_err().to_string();
    assert!(no_node.contains(": managed toolchain install failed: "), "{no_node}");
    assert!(
        !left
            .iter()
            .any(|name| name.to_string_lossy().starts_with("container-bake-"))
    );
}
