//! The real collaborators, as far as they work without a Docker and a forge.

use std::collections::BTreeMap;
use std::env::consts::EXE_SUFFIX;
use std::io::{self, ErrorKind};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::{Account, Container, Pool};
#[cfg(unix)]
use kinhin_core::command::{Command, CommandError, Reach, SystemRunner};
use kinhin_core::host;
#[cfg(unix)]
use kinhin_daemon::JobOutput;
use kinhin_daemon::{
    CommandLineTools, HostAgentSource, ImageFound, Outside, RunnerFeeds, SwapGate, TartImage, ThisMachine,
    WantedContainers, Workshop,
};
use kinhin_domain::{
    AccountName, BuildKind, ForgeId, HostArch, HostFacts, HostOs, InstanceNaming, LinuxPlatform, RepoRoute,
    RuntimeHealth, RuntimeId, Secret, StepPairings, Timestamp,
};
use kinhin_runtimes::{HostAgent, Launch, Launched, Launcher, Outcome};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::{Call, FaultyOs};
use tokio_util::sync::CancellationToken;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

#[cfg(unix)]
use crate::world::until;
use crate::world::{CONFIG, World};

/// `strict` keeps the runner of this account outside its containers.
const BITBUCKET: &str = "accounts: [{name: team, forge: bitbucket, scope: team/project}]
docker: {image: runner, max_slots: 20}
runtimes: {default: docker, tart: {enabled: false}}
isolation: strict
";

/// Starts VMs that never end by themselves.
struct FakeVms;

impl Launcher for FakeVms {
    fn launch(&self, _launch: Launch) -> io::Result<Box<dyn Launched>> {
        Ok(Box::new(Running))
    }
}

struct Running;

impl Launched for Running {
    fn outcome(&mut self) -> Option<Outcome> {
        None
    }
}

/// This machine, but `runner` answers for its programs.
pub fn this_machine(world: &World, workshop: &Workshop, runner: Arc<FakeRunner>) -> ThisMachine {
    ThisMachine {
        facts: host::facts(),
        support: world.folder.path().to_owned(),
        home: workshop.home.clone(),
        path: None,
        docker: None,
        environment: BTreeMap::new(),
        pairings: StepPairings::served(BuildKind::Release, |_| None),
        runner,
        launcher: Arc::new(FakeVms),
        supervisor: "/opt/kinhin".into(),
        temporary_directory: world.folder.path().to_owned(),
        os: Arc::new(FaultyOs::new()),
        clock: workshop.clock.clone(),
        log: workshop.log.clone(),
        redactor: workshop.redactor.clone(),
        naming: workshop.naming.clone(),
        agent_source: HostAgentSource::default(),
        // Nobody is there, so the versions that kinhin knows are taken.
        runner_feeds: RunnerFeeds {
            github: "http://127.0.0.1:1".to_owned(),
            gitea: "http://127.0.0.1:1".to_owned(),
            gitlab: "http://127.0.0.1:1".to_owned(),
        },
        swaps: SwapGate::default(),
    }
}

/// A program that is only found, never run.
pub fn install(folder: &Path, name: &str) -> PathBuf {
    let program = folder.join(format!("{name}{EXE_SUFFIX}"));
    std::fs::write(&program, "").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&program, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    program
}

/// The `PATH` of a service has none of the folders of Homebrew.
#[tokio::test]
async fn the_programs_for_an_install_are_found_like_the_others() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let folder = world.folder.path().join("bin");
    std::fs::create_dir(&folder).unwrap();
    let tool = install(&folder, "a-tool");
    machine.path = Some(folder.clone().into());
    let docker = install(world.folder.path(), "docker");
    machine.docker = Some(docker.clone());
    let installer = machine.tool_installer();
    assert_eq!((installer.find)("a-tool"), Some(tool));
    assert_eq!((installer.find)("docker"), Some(docker));
    assert_eq!((installer.find)("no-such-tool"), None);
    let path = installer.search_path.unwrap();
    assert!(path.ends_with(folder.to_str().unwrap()), "{path}");
}

/// All that a cancelled command started ends with it.
#[cfg(unix)]
#[tokio::test]
async fn a_cancelled_install_takes_its_children_along() {
    use std::io::{BufRead, BufReader};
    use std::os::unix::fs::PermissionsExt;

    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    machine.path = Some(world.folder.path().into());
    // Whoever reads the pipe learns when the last program that writes to it is gone.
    let (pipe, is_there) = (world.folder.path().join("pipe"), world.folder.path().join("is-there"));
    let script = format!(
        "#!/bin/sh\nmkfifo '{0}'\n: >'{1}'\n(echo started; exec sleep 600) >'{0}' &\nwait\n",
        pipe.display(),
        is_there.display()
    );
    let program = world.folder.path().join("a-tool");
    std::fs::write(&program, script).unwrap();
    std::fs::set_permissions(&program, std::fs::Permissions::from_mode(0o755)).unwrap();
    let output = Arc::new(JobOutput::new(world.redactor.clone()));
    let runner = output.of_commands(machine.tool_installer().runner);
    let cancel = CancellationToken::new();
    let running = {
        let (cancel, command) = (cancel.clone(), Command::new(program, ["install"]));
        tokio::spawn(async move { runner.run(&command, &cancel).await })
    };
    until("the pipe is there", async || is_there.exists()).await;
    let reader = tokio::task::spawn_blocking(move || {
        let mut lines = BufReader::new(std::fs::File::open(pipe).unwrap()).lines();
        assert_eq!(lines.next().unwrap().unwrap(), "started");
        cancel.cancel();
        lines.count()
    });
    let error = running.await.unwrap().unwrap_err();
    assert!(matches!(error, CommandError::Cancelled), "{error}");
    assert_eq!(reader.await.unwrap(), 0);
}

/// The Docker parts of `SetupStatusComputerTests`.
#[tokio::test]
async fn the_doctor_asks_docker() {
    let world = World::empty();
    let sandboxed = CONFIG.replace("max_slots: 20", "max_slots: 20, runtime_sandbox: gvisor");
    world.configure(&sandboxed);
    let (workshop, _writer) = world.workshop();
    let config = workshop.config().unwrap();
    let docker = config.docker.as_ref().unwrap();
    let runner = Arc::new(FakeRunner::new());
    runner.on("{{.ServerVersion}}", [Reply::says("29.1.0")]);
    runner.on("{{.OSType}}", [Reply::says("linux")]);
    runner.on(
        "{{.Architecture}}",
        [
            Reply::says("arm64\n"),
            Reply::fails(1, "Error response from daemon: No such image: runner"),
            Reply::fails(1, "permission denied\n"),
            Reply::Missing,
        ],
    );
    runner.on(
        "{{json .Server}}",
        [
            Reply::says(r#"{"Components": [{"Name": "runc", "Version": "1.4.0"}]}"#),
            Reply::Missing,
        ],
    );
    let mut machine = this_machine(&world, &workshop, runner.clone());

    machine.docker = Some(world.folder.path().join("nothing"));
    let missing = machine.examine_docker(Some(docker)).await;
    assert!(!missing.is_installed && missing.image.is_none());
    assert!(matches!(missing.health, Some(RuntimeHealth::Missing { .. })));
    assert_eq!(runner.calls().len(), 0);

    machine.docker = Some(install(world.folder.path(), "docker"));
    install(world.folder.path(), "runsc");
    machine.path = Some(world.folder.path().into());
    let unused = machine.examine_docker(None).await;
    assert!(unused.is_installed);
    assert_eq!((unused.health, unused.has_sandbox), (None, None));
    assert_eq!(runner.calls().len(), 0);

    let found = machine.examine_docker(Some(docker)).await;
    assert_eq!(found.health, Some(RuntimeHealth::Ready));
    assert_eq!(found.image, Some(ImageFound::Yes("arm64".to_owned())));
    assert_eq!(found.has_sandbox, Some(true));
    assert_eq!(found.versions.unwrap().runc.as_deref(), Some("1.4.0"));

    let found = machine.examine_docker(Some(docker)).await;
    assert_eq!((found.image, found.versions), (Some(ImageFound::No), None));
    let found = machine.examine_docker(Some(docker)).await;
    assert_eq!(found.image, Some(ImageFound::Unknown("permission denied".to_owned())));
    let found = machine.examine_docker(Some(docker)).await;
    assert!(matches!(found.image, Some(ImageFound::Unknown(why)) if why.contains("No such file")));
}

/// The container parts of `SetupStatusComputerTests`. What the machine is does not matter to the fake `container`.
#[tokio::test]
async fn the_doctor_asks_apples_container() {
    let world = World::empty();
    let (mut workshop, _writer) = world.workshop();
    let folder = world.folder.path();
    workshop.home = folder.join("home");
    let runner = Arc::new(FakeRunner::new());
    let running = || Reply::says("running");
    runner.on("status", [running(), running(), Reply::fails(1, "down")]);
    runner.on("image", [Reply::says("runner:latest\n"), Reply::fails(1, "denied")]);
    let mut machine = this_machine(&world, &workshop, runner.clone());
    machine.path = Some(folder.into());
    install(folder, "container");
    let mut container = Container::new("runner".to_owned(), LinuxPlatform::Arm64);
    let named = |name: &str, image: &str| Pool {
        name: Some(name.to_owned()),
        image: image.to_owned(),
        ..container.section.clone()
    };
    container.named_pools = vec![named("a", "runner"), named("b", "other"), named("c", "runner")];
    world.configure(CONFIG);
    let mut config = workshop.config().unwrap();
    config.container = Some(container);
    let mac = HostFacts {
        os: HostOs::MacOs,
        arch: HostArch::X86_64,
        ..host::facts()
    };
    let linux = HostFacts {
        os: HostOs::Linux,
        ..mac
    };
    let any = WantedContainers::Any;
    assert_eq!(
        machine.container_findings(&mac, None, WantedContainers::Used).await,
        None
    );
    assert_eq!(machine.container_findings(&linux, Some(&config), any).await, None);
    assert_eq!(runner.calls().len(), 0);

    let found = machine.container_findings(&mac, Some(&config), any).await.unwrap();
    assert_eq!(found.health, RuntimeHealth::Ready);
    assert_eq!(found.missing_images, Some(Ok(vec!["other".to_owned()])));
    assert!(found.program.is_some() && found.blocked.is_some() && !found.has_kernel);
    let kernels = workshop
        .home
        .join("Library/Application Support/com.apple.container/kernels");
    std::fs::create_dir_all(&kernels).unwrap();
    std::fs::write(kernels.join("default.kernel-arm64"), "").unwrap();
    let found = machine.container_findings(&mac, Some(&config), any).await.unwrap();
    assert!(found.has_kernel);
    assert!(found.missing_images.unwrap().unwrap_err().contains("denied"));
    // One that does not work is not asked about images.
    let found = machine.container_findings(&mac, Some(&config), any).await.unwrap();
    assert!(!found.health.is_ready() && found.missing_images.is_none());

    // The disk that the config names is away, so nothing is asked.
    let asked = runner.calls().len();
    config.storage.container_app_root = Some("/Volumes/kinhin-test-away/container".to_owned());
    let found = machine.container_findings(&mac, Some(&config), any).await.unwrap();
    let RuntimeHealth::Broken(why) = found.health else {
        panic!("its disk is away");
    };
    assert!(
        why.contains("container_app_root") && why.contains("is not mounted"),
        "{why}"
    );
    assert_eq!((found.has_kernel, runner.calls().len()), (false, asked));

    // Another system has none, and there is one also for what an earlier config left.
    assert!(machine.containers_on(HostOs::Linux, Some(&config)).is_none());
    let runtime = machine.containers_on(HostOs::MacOs, None).unwrap();
    assert_eq!(runtime.id(), RuntimeId::AppleContainer);
    let is_mac = cfg!(target_os = "macos");
    assert_eq!(machine.apple_runtime(&config).is_some(), is_mac);
    machine.path = None;
    machine.home = folder.join("nobody");
    assert_eq!(machine.examine_container(Some(&config), any).await.is_some(), is_mac);
}

/// Real programs in the place of Tart: one that hangs, and one that fails. On a Mac this also searches the real log, twice,
/// because the second search finds what the first one wrote there about itself.
#[cfg(unix)]
#[tokio::test]
async fn a_tart_that_hangs_or_fails_was_not_killed_by_gatekeeper() {
    use std::os::unix::fs::PermissionsExt;

    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    machine.runner = Arc::new(SystemRunner::new(Reach::Group));
    world.configure(CONFIG);
    let mut config = workshop.config().unwrap();
    config.tart_enabled = true;
    let mac = HostFacts {
        os: HostOs::MacOs,
        ..host::facts()
    };
    let program = |name: &str, script: &str| {
        let program = world.folder.path().join(name);
        std::fs::write(&program, script).unwrap();
        std::fs::set_permissions(&program, std::fs::Permissions::from_mode(0o755)).unwrap();
        Some(program.to_string_lossy().into_owned())
    };
    config.guest.tart_path = program("fails", "#!/bin/sh\necho no >&2\nexit 1\n");
    for _ in 0..2 {
        let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
        assert_eq!(found.health, RuntimeHealth::Broken("exited with code 1: no".to_owned()));
    }
    config.guest.tart_path = program("hangs", "#!/bin/sh\nexec sleep 600\n");
    let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
    assert!(
        matches!(&found.health, RuntimeHealth::TimedOut(why) if why.contains("did not answer in time")),
        "{:?}",
        found.health
    );
}

/// `CLTProbeTests`
#[tokio::test]
async fn the_doctor_asks_for_the_command_line_tools() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let runner = Arc::new(FakeRunner::new());
    let receipt = "package-id: com.apple.pkg.CLTools_Executables\nversion: 26.6.0.0.1781586589\nvolume: /\n";
    let receipts = [
        Reply::Missing,
        Reply::fails(1, "No receipt"),
        Reply::says("version:\n"),
        Reply::says(receipt),
        Reply::says(receipt),
        Reply::says(receipt),
    ];
    runner.on("--pkg-info=com.apple.pkg.CLTools_Executables", receipts);
    let folder = "/Library/Developer/CommandLineTools\n";
    runner.on("-p", [Reply::fails(2, "error"), Reply::says("\n"), Reply::says(folder)]);
    let machine = this_machine(&world, &workshop, runner.clone());
    let linux = HostFacts {
        os: HostOs::Linux,
        ..host::facts()
    };
    let mac = HostFacts {
        os: HostOs::MacOs,
        ..linux
    };
    assert_eq!(machine.command_line_tools(&linux).await, None);
    assert_eq!(runner.calls().len(), 0);
    let installed = CommandLineTools::Installed {
        version: "26.6.0".to_owned(),
        system: mac.os_version,
    };
    for expected in [
        CommandLineTools::Missing,
        CommandLineTools::Missing,
        CommandLineTools::Missing,
        CommandLineTools::Unselected,
        CommandLineTools::Unselected,
        installed,
    ] {
        assert_eq!(machine.command_line_tools(&mac).await, Some(expected));
    }
    let is_mac = cfg!(target_os = "macos");
    runner.on("--pkg-info=com.apple.pkg.CLTools_Executables", [Reply::says("")]);
    assert_eq!(machine.examine_command_line_tools().await.is_some(), is_mac);
}

/// The Tart parts of `SetupStatusComputerTests`, and what an engine gets.
#[tokio::test]
async fn the_doctor_asks_tart() {
    let world = World::empty();
    let (mut workshop, _writer) = world.workshop();
    let folder = world.folder.path();
    workshop.home = folder.join("home");
    let runner = Arc::new(FakeRunner::new());
    let versions = (0..5).map(|_| Reply::says("2.40.0"));
    let versions = versions.chain([Reply::fails(1, "no"), Reply::fails(124, "")]);
    runner.on("--version", versions);
    let list = r#"[{"Name": "base", "Source": "local", "State": "stopped"}]"#;
    let denied = Reply::fails(1, "denied");
    runner.on(
        "list",
        [
            Reply::says(list),
            // An image that is not there is looked for once more.
            Reply::says(list),
            Reply::says(list),
            Reply::says(list),
            Reply::says(list),
            // The images of `images:`.
            Reply::says(list),
            Reply::says(list),
            denied,
            Reply::says(list),
        ],
    );
    let mut machine = this_machine(&world, &workshop, runner.clone());
    machine.path = Some(folder.into());
    let mac = HostFacts {
        os: HostOs::MacOs,
        arch: HostArch::X86_64,
        ..host::facts()
    };
    let linux = HostFacts {
        os: HostOs::Linux,
        ..mac
    };
    assert_eq!(machine.tart_findings(&linux, None).await, None);
    let found = machine.tart_findings(&mac, None).await.unwrap();
    assert!(matches!(found.health, RuntimeHealth::Missing { .. }));
    // Not whether there is a softnet: that is also looked for outside this test's folder, and a Mac can have one.
    assert_eq!((found.program, found.image), (None, None));

    let tart = install(folder, "tart");
    install(folder, "softnet");
    world.configure(CONFIG);
    let mut config = workshop.config().unwrap();
    assert_eq!(machine.tart_findings(&mac, Some(&config)).await, None);
    config.tart_enabled = true;
    for (image, expected) in [
        ("base", TartImage::Local),
        ("other", TartImage::Missing),
        ("ghcr.io/a/b", TartImage::Registry),
    ] {
        config.image.name = image.to_owned();
        let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
        assert_eq!((found.health, found.image), (RuntimeHealth::Ready, Some(Ok(expected))));
        assert!(found.has_softnet && found.blocked.is_some() && found.program.is_some());
    }
    let named = |name: &str| kinhin_config::Image {
        name: name.to_owned(),
        ..kinhin_config::Image::default()
    };
    config.images = vec![named("base"), named("other")];
    config.image.base_image = Some("ghcr.io/a/b".to_owned());
    let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
    assert_eq!(found.base, Some(TartImage::Registry));
    config.image.base_image = None;
    let expected = [("base", TartImage::Local), ("other", TartImage::Missing)].map(|(name, at)| (name.to_owned(), at));
    assert_eq!(found.named, expected.into());
    config.images.clear();
    // Where the config says that it is.
    config.guest.tart_path = Some(tart.to_string_lossy().into_owned());
    config.storage.tart_home = Some("/Volumes/big/tart".to_owned());
    let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
    assert!(found.image.unwrap().unwrap_err().contains("denied"));
    // One that does not work is not asked about images.
    let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
    assert!(matches!(found.health, RuntimeHealth::Broken(_)) && found.image.is_none());
    let found = machine.tart_findings(&mac, Some(&config)).await.unwrap();
    assert!(matches!(found.health, RuntimeHealth::TimedOut(_)) && found.image.is_none());

    assert!(machine.vms_on(HostOs::Linux, &config).is_none());
    let vms = machine.vms_on(HostOs::MacOs, &config).unwrap();
    assert_eq!(vms.id(), RuntimeId::Tart);
    let route = RepoRoute::new("acme/web", "ghcr.io/a/b", true, Duration::from_secs(30));
    let started = vms
        .provision(
            &InstanceNaming::default().instance_id("kinhin-1").unwrap(),
            &route,
            &CancellationToken::new(),
        )
        .await;
    let away = started.unwrap_err().to_string();
    assert!(away.contains("the volume /Volumes/big is not mounted"), "{away}");
    let is_mac = cfg!(target_os = "macos");
    assert_eq!(machine.tart_runtime(&config).is_some(), is_mac);
    machine.path = None;
    machine.home = folder.join("nobody");
    assert_eq!(machine.examine_tart(None).await.is_some(), is_mac);
}

/// `HostRunnerInstallerTests`, as healing uses it.
#[tokio::test]
async fn the_runner_agent_is_installed_from_its_releases() {
    // The SHA-256 of `abc`, as FIPS 180 gives it.
    const DIGEST: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    const GITEA: &[HostAgent] = &[HostAgent::Gitea];
    let server = MockServer::start().await;
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    machine.agent_source = HostAgentSource {
        releases: server.uri(),
        os: HostOs::Linux,
        arch: HostArch::X86_64,
        ..HostAgentSource::default()
    };
    assert_eq!(machine.has_host_agents(GITEA).await, Ok(false));
    let problem = machine.install_host_agents(GITEA).await.unwrap_err();
    assert!(problem.contains("404"), "{problem}");
    assert_eq!(machine.has_host_agents(GITEA).await, Ok(false));

    let folder = "/gitea/runner/releases/download/v9.9.9";
    for (at, body) in [
        (
            "/api/v1/repos/gitea/runner/releases/latest".to_owned(),
            r#"{"tag_name": "v9.9.9"}"#.to_owned(),
        ),
        (
            format!("{folder}/checksums.txt"),
            format!("{DIGEST}  gitea-runner-9.9.9-linux-amd64\n"),
        ),
        (format!("{folder}/gitea-runner-9.9.9-linux-amd64"), "abc".to_owned()),
    ] {
        let answer = ResponseTemplate::new(200).set_body_string(body);
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    assert_eq!(
        machine.install_host_agents(GITEA).await.as_deref(),
        Ok("gitea-runner 9.9.9")
    );
    assert_eq!(machine.has_host_agents(GITEA).await, Ok(true));

    let os = Arc::new(FaultyOs::new());
    os.fail(Call::CheckExecutable, 1, ErrorKind::Other);
    machine.os = os;
    assert!(machine.has_host_agents(GITEA).await.is_err());
}

#[tokio::test]
async fn a_daemon_can_be_made_for_this_machine() {
    let world = World::empty();
    let sandboxed = CONFIG.replace("max_slots: 20", "max_slots: 20, runtime_sandbox: gvisor");
    world.configure(&sandboxed);
    let (mut workshop, _writer) = world.workshop();
    let machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    assert_eq!(machine.free_disk_gb() > 0, machine.resources().free_disk_gb > 0);
    workshop.outside = Arc::new(machine);
    let built = workshop.engine().await.unwrap();
    assert_eq!(built.parts.runtime.id(), RuntimeId::Docker);
    assert_eq!(built.parts.host.id(), RuntimeId::Host);
    assert!(!built.engine.status().running);
    let _ = (built.parts.free_disk_gb)();
}

/// Each runtime has those whose steps it runs, also when none is served, so that one that is there is removed.
#[tokio::test]
async fn the_runners_outside_their_guests_are_looked_after() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let config = workshop.config().unwrap();
    let mut docker = config.docker.clone().unwrap();
    docker.disk_gb = Some(40);
    let machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let id = InstanceNaming::default().instance_id("kinhin-0a1b2c").unwrap();
    let folder = world.folder.path().join("outside-runners").join(id.as_str());
    std::fs::create_dir_all(&folder).unwrap();
    // A Mac is only played here, and so are its VMs and containers.
    let keep = |kind: &str| {
        let spec = format!(
            r#"{{"id": "{id}", "image": "img", "cpu": 1, "memoryMB": 1024, "bootTimeout": 1, "program": "/", "environment": "{kind}"}}"#
        );
        std::fs::write(folder.join("spec.json"), spec).unwrap();
        let containers = |config| machine.containers_on(HostOs::MacOs, config).unwrap();
        [
            machine.runtime(&docker, 5).keeps_runner_outside(&id),
            machine
                .vms_on(HostOs::MacOs, &config)
                .unwrap()
                .keeps_runner_outside(&id),
            containers(Some(&config)).keeps_runner_outside(&id),
            containers(None).keeps_runner_outside(&id),
        ]
    };
    // Windows can hold none in.
    let here = cfg!(unix);
    assert_eq!(keep("docker"), [here, false, false, false]);
    assert_eq!(keep("tart-vm"), [false, here, false, false]);
    assert_eq!(keep("apple-container"), [false, false, here, here]);
}

/// The doctor says what is missing.
#[tokio::test]
async fn a_machine_says_what_it_lacks_for_a_runner_outside() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    machine.docker = Some(world.folder.path().join("nothing"));
    let nowhere = world.folder.path().join("nowhere");
    let tart = install(world.folder.path(), "tart");
    let expected = match host::OS {
        HostOs::Linux => [Some("the docker CLI is not installed: kinhin setup repair docker"); 3],
        HostOs::MacOs => [
            Some(
                "strict Bitbucket steps run in Docker containers only on a Linux host: on a Mac every container shares \
                 one VM",
            ),
            Some("tart is not installed: kinhin setup repair tart"),
            Some("Softnet is not installed: kinhin setup repair tart"),
        ],
        HostOs::Windows => [None; 3],
    };
    // Its config says where Tart is. Nothing else is on the `PATH` of this machine or in the folders searched before it,
    // whatever the real one has there.
    machine.path = Some(world.folder.path().join("empty").into());
    let os = FaultyOs::new();
    os.serve_below(world.folder.path());
    machine.os = Arc::new(os);
    let lacks = [
        machine.outside_lacks(&[RuntimeId::Docker].into(), None).await,
        machine.outside_lacks(&[RuntimeId::Tart].into(), Some(&nowhere)).await,
        machine.outside_lacks(&[RuntimeId::Tart].into(), Some(&tart)).await,
    ];
    assert_eq!(
        lacks,
        expected.map(|text| text.into_iter().map(str::to_owned).collect())
    );
    // No step runs there.
    assert!(machine.outside_lacks(&[RuntimeId::Host].into(), None).await.is_empty());
}

/// `testServedBitbucket…` of `OutsideRunnersOnDockerTests`: the account runs in a trial, and the doctor says what it
/// lacks.
#[tokio::test]
async fn a_strict_bitbucket_account_waits_for_what_is_missing() {
    let mut world = World::empty();
    world.configure(BITBUCKET);
    let findings = async |world: &World| {
        let (workshop, _writer) = world.workshop();
        let security = workshop.doctor(false).await.unwrap().security.unwrap();
        let waits = "strict Bitbucket jobs wait: socat is not installed";
        (security.refused_accounts, security.warnings.join("\n").contains(waits))
    };
    let refused = (vec!["team".to_owned()], false);
    assert_eq!(findings(&world).await, refused);

    let is_on = |name: &str| (name == "KINHIN_TRIAL_BITBUCKET_DOCKER").then(|| "1".to_owned());
    world.pairings = StepPairings::served(BuildKind::Debug, is_on);
    let served = (Vec::new(), true);
    let is_linux = cfg!(target_os = "linux");
    assert_eq!(
        findings(&world).await,
        if is_linux { served.clone() } else { refused.clone() }
    );

    // The VMs of a Mac need no trial. Another system refuses this config.
    if cfg!(target_os = "macos") {
        world.configure(&BITBUCKET.replace("docker, tart: {enabled: false}", "tart, tart: {enabled: true}"));
        world.pairings = StepPairings::served(BuildKind::Release, |_| None);
        assert_eq!(findings(&world).await, served);
    }
}

#[tokio::test]
async fn the_programs_that_are_installed_are_found() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let folder = world.folder.path();
    machine.path = Some(folder.into());
    machine.docker = Some(install(folder, "docker"));
    install(folder, "brew");
    let found = machine.programs();
    assert_eq!(found.docker, machine.docker);
    // This machine can have another one in a usual folder, which comes first.
    assert!(found.homebrew.is_some());
    assert_eq!(
        found.docker_app.is_some(),
        Path::new("/Applications/Docker.app").exists()
    );
}

/// `TartCachePruneTests`
#[tokio::test]
async fn what_tart_pulled_is_kept_within_the_bounds_of_the_config() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let folder = world.folder.path();
    let runner = Arc::new(FakeRunner::new());
    // Nothing is being pulled.
    runner.on("-f", [Reply::fails(1, "")]);
    runner.on("prune", [Reply::says("")]);
    let machine = this_machine(&world, &workshop, runner.clone());
    let mut config = workshop.config().unwrap();
    config.guest.tart_path = Some(install(folder, "tart").to_string_lossy().into_owned());
    assert!(machine.pulled_on(HostOs::MacOs, &config).is_none(), "it has no bound");
    config.tart_cache.max_gb = 80;
    config.tart_cache.max_age_days = i64::MAX;
    assert!(machine.pulled_on(HostOs::Linux, &config).is_none());
    assert_eq!(machine.pulled_images(&config).is_some(), cfg!(target_os = "macos"));
    let pulled = machine.pulled_on(HostOs::MacOs, &config).unwrap();
    let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
    let done = pulled.prune(now, &CancellationToken::new()).await.unwrap();
    let expected = "pruned Tart's OCI cache (budget 80 GB, unused for 4294967295 days)";
    assert_eq!(done.as_deref(), Some(expected));
}

/// `CacheSweepLaunchTests`
#[tokio::test]
async fn the_downloads_of_toolchains_are_kept_within_the_bounds_of_the_config() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let cache = world.folder.path().join("toolchain-cache");
    std::fs::create_dir_all(cache.join("p1")).unwrap();
    std::fs::write(cache.join("p1/old"), "old").unwrap();
    let copy = cache.with_file_name("toolchain-layers").join("kinhin-gone");
    std::fs::create_dir_all(&copy).unwrap();
    let runner = Arc::new(FakeRunner::new());
    runner.on("list", [Reply::says("[]"), Reply::fails(1, "no")]);
    let machine = this_machine(&world, &workshop, runner);
    let mut config = workshop.config().unwrap();
    config.guest.tart_path = Some(install(world.folder.path(), "tart").to_string_lossy().into_owned());
    assert!(machine.downloads_on(HostOs::MacOs, &config).is_none(), "it has no VMs");
    config.tart_enabled = true;
    config.toolchain_cache.auto_prune = false;
    assert!(machine.downloads_on(HostOs::MacOs, &config).is_none());
    config.toolchain_cache.auto_prune = true;
    assert!(machine.downloads_on(HostOs::Linux, &config).is_none());
    assert_eq!(
        machine.toolchain_downloads(&config).is_some(),
        cfg!(target_os = "macos")
    );
    let downloads = machine.downloads_on(HostOs::MacOs, &config).unwrap();
    let cancel = CancellationToken::new();
    // So far from now that every file is old.
    let now = Timestamp::from_unix_seconds(4_000_000_000.0).unwrap();
    let done = downloads.prune(now, &cancel).await.unwrap();
    assert_eq!(
        done.as_deref(),
        Some("removed 1 old download(s) of toolchains (0.0 MB)")
    );
    assert!(!copy.exists() && !cache.join("p1/old").exists());
    assert_eq!(downloads.prune(now, &cancel).await.unwrap(), None);
    std::fs::create_dir(&copy).unwrap();
    assert!(downloads.prune(now, &cancel).await.is_err());
}

/// Nothing has to be configured for it.
#[tokio::test]
async fn a_forge_lists_what_a_token_sees() {
    let server = MockServer::start().await;
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let account = Account {
        name: AccountName::new("work").unwrap(),
        forge: ForgeId::Gitea,
        scope: String::new(),
        instance: Some(server.uri()),
        labels: None,
        allow_insecure_http: true,
        scale_set: None,
        isolation: None,
    };
    let ask = async || {
        let token = Secret::new("a-token".to_owned());
        machine.repositories(&account, token).await
    };
    assert!(ask().await.unwrap_err().contains("404"));
    let body = r#"{"ok": true, "data": [{"full_name": "acme/api"}]}"#;
    let answer = ResponseTemplate::new(200).set_body_string(body);
    Mock::given(path("/api/v1/repos/search"))
        .respond_with(answer)
        .mount(&server)
        .await;
    assert_eq!(ask().await, Ok(Some(vec!["acme/api".to_owned()])));
}

/// This machine reads the service where the install puts it, and the `PATH` that it was given.
#[tokio::test]
async fn the_doctor_reads_how_kinhin_was_installed() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let folder = world.folder.path();
    let text = |path: &Path| path.display().to_string();
    machine.environment = [
        ("KINHIN_LAUNCH_AGENTS_DIR".to_owned(), text(&folder.join("agents"))),
        ("XDG_CONFIG_HOME".to_owned(), text(folder)),
    ]
    .into();
    let found = machine.examine_install().unwrap();
    assert_eq!(
        (found.path.as_str(), found.source.as_str()),
        ("/opt/kinhin", "unmanaged")
    );
    assert_eq!((found.warnings, found.path_copies), (Vec::new(), None));

    let bins = ["one", "two"].map(|name| folder.join(name));
    for bin in &bins {
        std::fs::create_dir(bin).unwrap();
        install(bin, "kinhin");
    }
    machine.path = Some(std::env::join_paths(&bins).unwrap());
    let agent = "<plist version=\"1.0\"><dict><key>ProgramArguments</key><array><string>/gone/kinhin</string></array></dict></plist>";
    for (os, file, service) in [
        (HostOs::MacOs, "agents/com.kinhin.daemon.plist", agent),
        (
            HostOs::Linux,
            "systemd/user/kinhin.service",
            "[Service]\nExecStart=\"/gone/kinhin\" daemon\n",
        ),
    ] {
        let file = folder.join(file);
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(file, service).unwrap();
        machine.facts.os = os;
        let found = machine.examine_install().unwrap();
        assert_eq!(found.missing_daemon_binary.as_deref(), Some("/gone/kinhin"));
        assert_eq!((found.path_copies.unwrap().len(), found.warnings.len()), (2, 2));
    }
    machine.facts.os = HostOs::Windows;
    assert_eq!(machine.examine_install().unwrap().missing_daemon_binary, None);
    machine.supervisor = PathBuf::new();
    assert_eq!(machine.examine_install(), None);
}

/// The doctor's row about the task that starts the daemon, which only Windows has.
#[tokio::test]
async fn the_doctor_asks_windows_about_the_task() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let look = async |os, runner: FakeRunner| {
        let mut machine = this_machine(&world, &workshop, Arc::new(runner));
        machine.facts.os = os;
        machine.environment = [("SystemRoot".to_owned(), "windows".to_owned())].into();
        machine.examine_daemon_task().await.map(|row| (row.ok, row.detail))
    };
    assert_eq!(look(HostOs::Linux, FakeRunner::new()).await, None);
    let (ok, detail) = look(HostOs::Windows, FakeRunner::new()).await.unwrap();
    assert!(ok && detail.starts_with("not installed"), "{detail}");
    std::fs::write(world.folder.path().join("daemon-service.json"), "{}").unwrap();

    let who = || Reply::says("\"pc\\me\",\"S-1-5-21-1\"\r\n");
    let ended = |result: &str| {
        Reply::says(format!(
            "\"PC\",\"x\",\"N/A\",\"x\",\"x\",\"x\",\"{result}\",\"me\"\r\n"
        ))
    };
    let task = |xml: &str| Reply::says(xml);
    for (who, state, xml, ok, text) in [
        (who(), ended("267009"), task(""), true, "the scheduled task runs"),
        (
            who(),
            ended("1"),
            task(""),
            false,
            "the scheduled task does not run (last result 1)",
        ),
        (who(), ended("?"), task(""), false, "the scheduled task does not run —"),
        (
            who(),
            ended("0"),
            task("<Settings><Enabled>false</Enabled></Settings>"),
            false,
            "the scheduled task is switched off",
        ),
        (
            who(),
            Reply::fails(1, "no"),
            task(""),
            false,
            "the scheduled task is gone",
        ),
        (
            who(),
            Reply::Missing,
            task(""),
            false,
            "could not ask the Task Scheduler: ",
        ),
        (
            who(),
            ended("0"),
            Reply::Missing,
            false,
            "could not ask the Task Scheduler: ",
        ),
        (
            Reply::Missing,
            ended("0"),
            task(""),
            false,
            "could not ask the Task Scheduler: ",
        ),
        (
            task(""),
            ended("0"),
            task(""),
            false,
            "could not ask the Task Scheduler: Windows did not say",
        ),
    ] {
        let runner = FakeRunner::new();
        runner.on("/user", [who]);
        runner.on("/V", [state]);
        runner.on("/XML", [xml]);
        let (is_ok, detail) = look(HostOs::Windows, runner).await.unwrap();
        assert!(is_ok == ok && detail.starts_with(text), "{detail}");
    }
}
