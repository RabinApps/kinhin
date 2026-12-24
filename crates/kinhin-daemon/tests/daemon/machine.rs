//! The real collaborators, as far as they work without a Docker and a forge.

use std::env::consts::EXE_SUFFIX;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_config::Account;
use kinhin_daemon::{HostAgentSource, ImageFound, Outside, RunnerFeeds, ThisMachine, Workshop};
use kinhin_domain::{AccountName, ForgeId, HostArch, HostOs, RuntimeHealth, RuntimeId, Secret};
use kinhin_runtimes::HostAgent;
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::{Call, FaultyOs};
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{CONFIG, World};

/// This machine, but `runner` answers for its programs.
pub fn this_machine(world: &World, workshop: &Workshop, runner: Arc<FakeRunner>) -> ThisMachine {
    ThisMachine {
        support: world.folder.path().to_owned(),
        home: workshop.home.clone(),
        path: None,
        docker: None,
        runner,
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
