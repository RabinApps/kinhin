//! The real collaborators, as far as they work without a Docker and a forge.

use std::env::consts::EXE_SUFFIX;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_daemon::{ImageFound, Outside, ThisMachine, Workshop};
use kinhin_domain::{RuntimeHealth, RuntimeId};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::FaultyOs;

use crate::world::{CONFIG, World};

/// This machine, but `runner` answers for its programs.
fn this_machine(world: &World, workshop: &Workshop, runner: Arc<FakeRunner>) -> ThisMachine {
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
    }
}

/// A program that is only found, never run.
fn install(folder: &Path, name: &str) -> PathBuf {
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
