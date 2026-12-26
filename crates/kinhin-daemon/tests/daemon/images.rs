//! The images of the containers, over a scripted `docker` command. `ImageBuildServiceUpdateTests`.

use std::collections::BTreeSet;
use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_daemon::{
    Candidate, ImageError, ImageSource, InstalledImage, NoRollback, SetupError, UpdateStatus, VmSource,
};
use kinhin_domain::{CategorizedError, ErrorCategory, HostOs, LinuxPlatform, RuntimeId, Timestamp, ToolchainsConfig};
use kinhin_images::{CacheOwner, ProjectBake, ProjectImageLimits};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::FaultyOs;
use serde_json::json;
use tokio_util::sync::CancellationToken;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::machine::{install, this_machine};
use crate::world::{CONFIG, World, mac};

/// Whatever this machine has installed is not found.
fn own_disk(world: &World) -> Arc<FaultyOs> {
    let files = FaultyOs::new();
    files.serve_below(world.folder.path());
    Arc::new(files)
}

/// `world` gets a Docker, which `runner` answers for.
pub fn with_docker(world: &World) -> Arc<FakeRunner> {
    let (workshop, _writer) = world.workshop();
    let runner = Arc::new(FakeRunner::new());
    let mut machine = this_machine(world, &workshop, runner.clone());
    machine.os = own_disk(world);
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
    assert_eq!(images.bake.platform, LinuxPlatform::Arm64.into());
    let [followed] = &images.followed[..] else {
        panic!("one image has a base that can move");
    };
    let candidate = followed.image.clone();
    assert_eq!(candidate.image, "docker:mine");
    assert_eq!(images.baked(&candidate).await, None);

    let cancel = CancellationToken::new();
    images.update(&candidate.image, &cancel).await.unwrap();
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
    let installed = images.installed(RuntimeId::Docker, &cancel).await.unwrap();
    assert!(installed[0].is_configured);
    let names = ["mine".to_owned()];
    let targets = images.plan_deletion(&names, &installed).unwrap();
    images.remove(&targets, &cancel).await.unwrap();
    assert!(has("mine:latest"));
}

/// Notes that kinhin made the image `name` for projects.
pub fn made_for_projects(world: &World, name: &str) {
    let folder = world.file("state");
    std::fs::create_dir_all(&folder).unwrap();
    let record = json!([{
        "name": name, "key": "0123456789abcdef", "base": "vm", "summary": "go", "createdAt": "2026-01-01T00:00:00Z",
        "lastUsedAt": "2026-01-01T00:00:00Z", "toolchains": {"specs": ["go"], "brew": [], "stacks": []}, "shareCache": false
    }]);
    std::fs::write(folder.join("project-images.json"), record.to_string()).unwrap();
}

/// `world` gets a Mac with a Tart, which has the VMs `names`. `more` is added to the config.
pub fn with_tart(world: &World, names: &[&str], more: &str) -> Arc<FakeRunner> {
    with_vms(world, [vms(names)], more)
}

/// What Tart says when it has the VMs `names`.
pub fn vms(names: &[&str]) -> Reply {
    let vm = |name: &&str| json!({"Name": name, "Source": "local", "State": "stopped"});
    Reply::says(json!(names.iter().map(vm).collect::<Vec<_>>()).to_string())
}

/// The same with an answer for each time that it is asked for its VMs. The last one counts from then on.
pub fn with_vms(world: &World, answers: impl IntoIterator<Item = Reply>, more: &str) -> Arc<FakeRunner> {
    let runner = Arc::new(FakeRunner::new());
    let (workshop, _writer) = world.workshop();
    let folder = world.folder.path();
    let mut machine = this_machine(world, &workshop, runner.clone());
    machine.os = own_disk(world);
    machine.docker = Some(install(folder, "docker"));
    machine.facts.os = HostOs::MacOs;
    // A key that is there, so that nothing makes one.
    let keys = machine.home.join(".tart/ssh");
    std::fs::create_dir_all(&keys).unwrap();
    std::fs::write(keys.join("id_ed25519"), "private").unwrap();
    std::fs::write(keys.join("id_ed25519.pub"), "ssh-ed25519 AAAA kinhin\n").unwrap();
    *world.outside.images.lock().unwrap() = Some(machine);

    let tart = install(folder, "tart").display().to_string();
    world.configure(&format!("{CONFIG}tart_path: '{tart}'\n{more}"));
    runner.on("list", answers);
    runner.on("ip", [Reply::says("192.168.64.3\n")]);
    runner.on(
        "exec",
        [Reply::says("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey\n")],
    );
    // The answer to `uname -s`. Every other script says the same, which nobody reads.
    runner.on("BatchMode=yes", [Reply::says("Linux\n")]);
    runner
}

pub fn has_call(runner: &FakeRunner, words: &[&str]) -> bool {
    runner
        .calls()
        .iter()
        .any(|call| call[1..].starts_with(&words.iter().map(|&word| word.to_owned()).collect::<Vec<_>>()))
}

#[tokio::test]
async fn an_image_of_vms_is_made_too() {
    let server = registry().await;
    let reference = format!("{}/me/base:24", server.address());
    let world = World::empty();
    let more = format!(
        "image: vm\nbase_image: my-base\nimages: [{{name: far, base_image: '{reference}', labels: [far], update: auto}}]\n"
    );
    let runner = with_tart(&world, &["my-base", "vm"], &more);
    let images = world.workshop().0.images().await.unwrap();
    assert_eq!(images.runtimes(), [RuntimeId::Tart, RuntimeId::Docker]);
    let cancel = CancellationToken::new();
    images.prepare_vm(&images.vm, &cancel).await.unwrap();
    assert!(has_call(&runner, &["clone", "my-base"]));
    images.update("far", &cancel).await.unwrap();
    assert!(has_call(
        &runner,
        &["pull", &format!("{}@sha256:aa", reference.replace(":24", ""))]
    ));
    let far = Candidate {
        image: "far".to_owned(),
        reference,
    };
    assert_eq!(images.baked(&far).await.as_deref(), Some("sha256:aa"));
    // The engine asks for it when it starts.
    images.sweep().await;

    images
        .create_linux_vm("mine", VmSource::Image("ghcr.io/me/linux:1"), &cancel)
        .await
        .unwrap();
    assert!(has_call(&runner, &["clone", "ghcr.io/me/linux:1", "mine"]));

    runner.on("images", [Reply::says("vm:latest\t650MB\n")]);
    let mut installed = images.installed(RuntimeId::Tart, &cancel).await.unwrap();
    assert!(installed.iter().all(|image| image.is_configured));
    installed.extend(images.installed(RuntimeId::Docker, &cancel).await.unwrap());
    // A name can stand for an image of each.
    let targets = images.plan_deletion(&["vm".to_owned()], &installed).unwrap();
    assert_eq!(targets.len(), 2);
    images.remove(&targets[..1], &cancel).await.unwrap();
    images.remove(&targets[1..], &cancel).await.unwrap();
    assert!(has_call(&runner, &["delete", "vm"]) && has_call(&runner, &["image", "rm", "vm:latest"]));
}

/// `world` gets a Mac on which `container` is installed when `is_installed`. `container` is that section of its config.
pub fn with_containers(world: &World, is_installed: bool, container: &str) -> Arc<FakeRunner> {
    let runner = Arc::new(FakeRunner::new());
    let (workshop, _writer) = world.workshop();
    let folder = world.folder.path();
    let mut machine = this_machine(world, &workshop, runner.clone());
    machine.os = own_disk(world);
    machine.docker = Some(install(folder, "docker"));
    machine.facts.os = HostOs::MacOs;
    machine.path = Some(folder.into());
    *world.machine.lock().unwrap() = mac();
    if is_installed {
        install(folder, "container");
    }
    *world.outside.images.lock().unwrap() = Some(machine);
    world.configure(&format!("{CONFIG}{container}"));
    runner.on("--quiet", [Reply::says("one:latest\nold:latest\n")]);
    runner.on("--all", [Reply::says("[]")]);
    runner
}

#[tokio::test]
async fn an_image_of_apple_containers_is_made_too() {
    let server = registry().await;
    let reference = format!("{}/me/base:24", server.address());
    let world = World::empty();
    let container = format!(
        "container: {{pools: {{a: {{image: one, base_image: '{reference}'}}, b: {{image: two, base_image: 'debian:13', \
         labels: [b]}}}}}}\n"
    );
    let runner = with_containers(&world, true, &container);
    let images = world.workshop().0.images().await.unwrap();
    let targets: Vec<_> = images.containers.iter().map(|bake| bake.linux.target.clone()).collect();
    assert_eq!(targets, ["one", "two"]);
    assert_eq!(images.container_bake("two"), images.containers[1]);
    let all = [RuntimeId::Tart, RuntimeId::Docker, RuntimeId::AppleContainer];
    assert_eq!(images.runtimes(), all);

    let cancel = CancellationToken::new();
    images.prepare_container(&images.containers[1], &cancel).await.unwrap();
    assert!(has_call(&runner, &["build", "--tag", "two"]));
    images.update("container:one", &cancel).await.unwrap();
    assert!(has_call(&runner, &["build", "--tag", "one"]));
    let one = Candidate {
        image: "container:one".to_owned(),
        reference,
    };
    assert_eq!(images.baked(&one).await.as_deref(), Some("sha256:aa"));
    images.remove_container_builder(&cancel).await.unwrap();
    assert!(has_call(&runner, &["builder", "delete"]));

    let left = world.folder.path().join("state/container-bake-old");
    std::fs::create_dir_all(&left).unwrap();
    images.sweep().await;
    assert!(!left.exists());

    let installed = images.installed(RuntimeId::AppleContainer, &cancel).await.unwrap();
    let configured: Vec<_> = installed.iter().map(|image| image.is_configured).collect();
    assert_eq!(configured, [false, true]);
    let targets = images.plan_deletion(&["old".to_owned()], &installed).unwrap();
    images.remove(&targets, &cancel).await.unwrap();
    assert!(has_call(&runner, &["image", "delete", "old:latest"]));
    runner.on("image", [Reply::Missing]);
    assert!(images.remove(&targets, &cancel).await.is_err());
}

/// Its images are of interest when somebody can have made one.
#[tokio::test]
async fn apple_containers_count_when_they_are_wanted_or_installed() {
    for (is_installed, container, expected) in [
        (false, "", false),
        (true, "", true),
        (false, "container: {image: one}\n", true),
    ] {
        let world = World::empty();
        with_containers(&world, is_installed, container);
        let images = world.workshop().0.images().await.unwrap();
        let has = images.runtimes().contains(&RuntimeId::AppleContainer);
        assert_eq!(has, expected, "{is_installed} {container}");
        assert_eq!(images.container_bake("x").linux.base.reference, "ubuntu:24.04");
    }
}

/// One image that stays does not keep the others.
#[tokio::test]
async fn what_stays_is_said_at_the_end() {
    let world = World::empty();
    let runner = with_tart(&world, &["vm"], "image: vm\n");
    let images = world.workshop().0.images().await.unwrap();
    let cancel = CancellationToken::new();
    runner.on("images", [Reply::says("vm:latest\t650MB\n")]);
    runner.on("delete", [Reply::fails(1, "it is locked")]);
    runner.on("rm", [Reply::fails(1, "conflict"), Reply::Missing]);
    let mut installed = images.installed(RuntimeId::Tart, &cancel).await.unwrap();
    installed.extend(images.installed(RuntimeId::Docker, &cancel).await.unwrap());
    let error = images.remove(&installed, &cancel).await.unwrap_err().to_string();
    assert!(
        error.contains("tart/vm: ") && error.contains("; docker/vm:latest: conflict"),
        "{error}"
    );
    // Nobody knows what Docker did, which is no answer about one image.
    let error = images.remove(&installed[1..], &cancel).await.unwrap_err();
    assert!(!error.to_string().contains("target(s)"), "{error}");
    cancel.cancel();
    assert!(
        images
            .remove(&installed[..1], &cancel)
            .await
            .unwrap_err()
            .is_cancelled()
    );
}

/// Nothing starts from the images of a Tart that is turned off.
#[tokio::test]
async fn images_that_nothing_starts_from_are_not_followed() {
    let world = World::empty();
    with_tart(&world, &[], "image: vm\nbase_image: ubuntu\n");
    let images = world.workshop().0.images().await.unwrap();
    assert!(!images.wants_vms());
    let followed: Vec<_> = images.followed.into_iter().map(|followed| followed.name).collect();
    assert_eq!(followed, ["runner"]);
}

/// The base that kinhin takes without a config, and what another system says about it.
#[tokio::test]
async fn only_a_mac_has_images_of_vms() {
    let world = World::empty();
    let runner = with_docker(&world);
    if let Some(machine) = world.outside.images.lock().unwrap().as_mut() {
        machine.facts.os = HostOs::Linux;
    }
    let images = world.workshop().0.images().await.unwrap();
    assert!(images.wants_vms() && images.followed.is_empty());
    assert_eq!(images.vm.target, "tahoe-base");
    assert_eq!(images.runtimes(), [RuntimeId::Docker]);
    images.sweep().await;
    let cancel = CancellationToken::new();
    for result in [
        images.prepare_vm(&images.vm, &cancel).await,
        images.update("tahoe-base", &cancel).await,
        images.create_linux_vm("mine", VmSource::Image("a/b"), &cancel).await,
        images.installed(RuntimeId::Tart, &cancel).await.map(drop),
        images.project_images(&cancel).await.map(drop),
        images.bake_project(&go_bake(), &cancel).await,
        images
            .prune_projects(
                A_MONTH,
                &BTreeSet::new(),
                Timestamp::from_unix_seconds(1_800_000_000.0).unwrap(),
                &cancel,
            )
            .await
            .map(drop),
    ] {
        assert_eq!(result.unwrap_err().to_string(), "Tart VMs only run on a Mac");
    }
    let bake = images.container_bake("ci");
    for result in [
        images.prepare_container(&bake, &cancel).await,
        images.remove_container_builder(&cancel).await,
        images.installed(RuntimeId::AppleContainer, &cancel).await.map(drop),
    ] {
        assert_eq!(result.unwrap_err().to_string(), "Apple containers only run on a Mac");
    }
    assert!(runner.calls().is_empty());

    let gone = InstalledImage {
        runtime: RuntimeId::Tart,
        name: "vm".to_owned(),
        size_gb: None,
        is_configured: false,
        is_owned: true,
        is_required: false,
        used_by: Vec::new(),
        toolchains: Vec::new(),
    };
    assert!(images.remove(std::slice::from_ref(&gone), &cancel).await.is_err());
    let gone = InstalledImage {
        runtime: RuntimeId::AppleContainer,
        ..gone
    };
    assert!(images.remove(std::slice::from_ref(&gone), &cancel).await.is_err());

    // The same without a config.
    if let Some(machine) = world.outside.images.lock().unwrap().as_mut() {
        machine.facts.os = HostOs::MacOs;
    }
    assert_eq!(images.runtimes(), [RuntimeId::Tart, RuntimeId::Docker]);
    let error = images.prepare_vm(&images.vm, &cancel).await.unwrap_err();
    assert!(matches!(error, ImageError::NoCredentials));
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
    assert_eq!(images.bake.platform, LinuxPlatform::Amd64.into());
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
    if let Some(machine) = world.outside.images.lock().unwrap().as_mut() {
        machine.facts.os = HostOs::MacOs;
    }
    for result in [
        images.prepare(&images.bake, &cancel).await,
        images.update("docker:mine", &cancel).await,
        images.prepare_vm(&images.vm, &cancel).await,
        images.prepare_container(&images.container_bake("ci"), &cancel).await,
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

/// `ImageUpdateCommand.runRollback`, for each runtime.
#[tokio::test]
async fn an_image_goes_back_to_the_version_before() {
    let world = World::empty();
    let runner = with_tart(&world, &["vm"], "image: vm\ncontainer: {image: apple}\n");
    let folder = world.folder.path();
    install(folder, "container");
    *world.machine.lock().unwrap() = mac();
    world.outside.images.lock().unwrap().as_mut().unwrap().path = Some(folder.into());
    let config = std::fs::read_to_string(world.paths().config()).unwrap();
    world.configure(&config.replace("tart: {enabled: false}", "tart: {enabled: true}"));
    let images = world.workshop().0.images().await.unwrap();
    let cancel = CancellationToken::new();
    let error = async |name| images.earlier(name).await.unwrap_err();
    assert_eq!(error(None).await, NoRollback::NotBaked("vm".to_owned()));
    assert_eq!(
        error(Some("other")).await,
        NoRollback::NotConfigured("other".to_owned())
    );

    let record = |image: &str, digests: &[&str]| json!({"image": image, "source": "ghcr.io/me/base:1", "digests": digests, "bakedAt": "2026-12-01T00:00:00Z"});
    let both = ["sha256:bb", "sha256:aa"];
    let write = |records: serde_json::Value| {
        let state = world.paths().state();
        std::fs::create_dir_all(&state).unwrap();
        std::fs::write(state.join("baked-images.json"), records.to_string()).unwrap();
    };
    write(json!([record("vm", &both[..1])]));
    assert_eq!(
        error(Some("vm")).await.to_string(),
        "'vm' was only baked once from ghcr.io/me/base:1, so there is no earlier digest to roll back to"
    );
    write(json!([
        record("vm", &both),
        record("docker:runner", &both),
        record("container:apple", &both)
    ]));
    for (name, key) in [
        (None, "vm"),
        (Some("runner"), "docker:runner"),
        (Some("container:apple"), "container:apple"),
    ] {
        let earlier = images.earlier(name).await.unwrap();
        assert_eq!((earlier.image.as_str(), earlier.digest.as_str()), (key, "sha256:aa"));
        images.roll_back(&earlier, &cancel).await.unwrap();
        let candidate = Candidate {
            image: key.to_owned(),
            reference: earlier.source,
        };
        assert_eq!(images.baked(&candidate).await.as_deref(), Some("sha256:aa"));
    }
    assert!(has_call(&runner, &["pull", "ghcr.io/me/base@sha256:aa"]));
    assert!(has_call(&runner, &["build", "--tag", "apple"]));
}

/// 0 images is no limit.
const A_MONTH: ProjectImageLimits = ProjectImageLimits {
    most: 0,
    max_age_days: 30,
};

fn go_bake() -> ProjectBake {
    ProjectBake {
        base: "vm".to_owned(),
        toolchains: ToolchainsConfig {
            specs: Some(vec!["go@1.22.5".to_owned()]),
            ..ToolchainsConfig::default()
        },
        cache: None,
    }
}

/// The engine makes them, and removes them when nobody asks for them any more.
#[tokio::test]
async fn an_image_for_projects_is_made_and_removed() {
    let world = World::empty();
    let bake = go_bake();
    let name = bake.name();
    let runner = with_tart(&world, &["vm", &name], "image: vm\n");
    let images = world.workshop().0.images().await.unwrap();
    let cancel = CancellationToken::new();
    images.prepare_project(&bake, &cancel).await.unwrap();
    let clones = || runner.calls().iter().filter(|call| call[1] == "clone").count();
    let first = clones();
    assert!(first > 0);
    // `kinhin image prepare --project` for one that is there.
    images.prepare_project(&bake, &cancel).await.unwrap();
    assert_eq!(clones(), first);
    let expected = BTreeSet::from([name.clone()]);
    assert_eq!(images.project_images(&cancel).await.unwrap(), expected);
    assert_eq!(images.project_cache(&name).await, None);

    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::Linux;
    images.prepare_project(&bake, &cancel).await.unwrap_err();
    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::MacOs;

    let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
    images.used_projects(expected.clone(), now).await;
    let record = std::fs::read_to_string(world.file("state/project-images.json")).unwrap();
    assert!(record.contains(&name), "{record}");
    let now = Timestamp::from_unix_seconds(2_000_000_000.0).unwrap();
    let nothing = images.prune_projects(A_MONTH, &expected, now, &cancel).await.unwrap();
    assert_eq!(nothing, [""; 0]);
    let gone = images
        .prune_projects(A_MONTH, &BTreeSet::new(), now, &cancel)
        .await
        .unwrap();
    assert_eq!(gone, std::slice::from_ref(&name));
    assert!(has_call(&runner, &["delete", &name]));
}

#[tokio::test]
async fn an_image_with_a_cache_tells_its_vms() {
    let world = World::empty();
    with_tart(&world, &["vm"], "image: vm\n");
    let images = world.workshop().0.images().await.unwrap();
    let cancel = CancellationToken::new();
    let cached = ProjectBake {
        cache: Some(CacheOwner::new("github", "acme/api")),
        ..go_bake()
    };
    images.bake_project(&cached, &cancel).await.unwrap();
    let cache = images.project_cache(&cached.name()).await.unwrap();
    assert_eq!(cache.key, cached.key());
}
