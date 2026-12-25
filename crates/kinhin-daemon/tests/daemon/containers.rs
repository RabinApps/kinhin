//! `containers_list`, the `container_*` methods and `volume_delete`. `ContainersModelTests`.

use std::io::ErrorKind;
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_domain::{HostOs, RuntimeId, Timestamp};
use kinhin_runtimes::{ContainerTool, InstanceLedger, Lease, Services, Tool};
use kinhin_schema::rpc::{self, ContainerRequest, ContainersListReply, RpcMethod, VolumeDeleteRequest};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use serde_json::json;

use crate::calls::refusal;
use crate::machine::{install, this_machine};
use crate::world::{Running, World, ask, read};

const WEB: &str = "1111111111111111111111111111111111111111111111111111111111111111";
const OURS: &str = "2222222222222222222222222222222222222222222222222222222222222222";

/// Gives `world` Docker, and Apple's `container` behind it.
fn with_tools(world: &World) -> Arc<FakeRunner> {
    let runner = Arc::new(FakeRunner::new());
    let services = Services {
        runner: runner.clone(),
        redactor: world.redactor.clone(),
        log: world.workshop().0.log,
    };
    let tool = |name: &str| Tool::new(PathBuf::from(name), services.clone());
    let tools = vec![
        ContainerTool::docker(tool("docker")),
        ContainerTool::apple(tool("container")),
    ];
    *world.outside.container_tools.lock().unwrap() = tools;
    runner
}

fn row(id: &str, name: &str, state: &str) -> String {
    json!({"ID": id, "Names": name, "Image": "nginx", "State": state, "Status": "Up 3 hours"}).to_string()
}

/// The containers `web` and `name`, both running.
fn show(runner: &FakeRunner, name: &str) {
    let rows = [row(WEB, "web", "running"), row(OURS, name, "running")];
    runner.on("ps", [Reply::says(rows.join("\n"))]);
}

fn container(id: &str) -> ContainerRequest {
    ContainerRequest {
        id: id.to_owned(),
        runtime: rpc::RuntimeId::Docker,
    }
}

fn has_run(runner: &FakeRunner, command: &str) -> bool {
    runner.calls().iter().any(|call| call.join(" ") == command)
}

async fn list(daemon: &Running) -> ContainersListReply {
    ask(&daemon.client, RpcMethod::ContainersList).await
}

/// Which of the containers are kinhin's.
fn managed(found: &ContainersListReply) -> Vec<&str> {
    let ours = found.containers.iter().filter(|container| container.managed);
    ours.map(|container| container.name.as_str()).collect()
}

#[tokio::test]
async fn every_container_and_volume_is_listed() {
    // Without a config, as before the setup.
    let world = World::empty();
    let runner = with_tools(&world);
    let rows = [row(WEB, "kinhin-web", "running"), row(OURS, "old", "exited")];
    runner.on("ps", [Reply::says(rows.join("\n"))]);
    runner.on("volume", [Reply::says(r#"{"Name":"data"}"#)]);
    let usage = |name: &str| json!({"Name": name, "CPUPerc": "1.5%", "MemUsage": "5MiB / 10MiB"}).to_string();
    let measured = [usage("kinhin-web"), usage("old")].join("\n");
    runner.on("stats", [Reply::says(measured), Reply::fails(1, "no cgroups")]);
    let daemon = world.start().await;

    let found = list(&daemon).await;
    assert_eq!(found.runtime, rpc::RuntimeId::Docker);
    assert_eq!(
        found.installed,
        [rpc::RuntimeId::Docker, rpc::RuntimeId::AppleContainer]
    );
    assert_eq!(found.volumes, ["data"]);
    let [web, old] = found.containers.as_slice() else {
        panic!("{found:?}");
    };
    assert_eq!((web.id.as_str(), web.image.as_str()), (WEB, "nginx"));
    assert_eq!(web.status.as_deref(), Some("Up 3 hours"));
    assert_eq!(web.usage.as_ref().unwrap().memory_used_mb, Some(5));
    assert_eq!((old.state.as_str(), &old.usage), ("exited", &None));
    // The name proves nothing.
    assert_eq!(managed(&found), [""; 0]);

    // The next look has no numbers, and is still a list.
    assert_eq!(list(&daemon).await.containers[0].usage, None);
    assert!(daemon.logged("no usage: docker: reading container stats failed: no cgroups"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_client_chooses_the_runtime() {
    let world = World::empty();
    let runner = with_tools(&world);
    runner.on(
        "--all",
        [
            Reply::says(r#"[{"id":"web","status":"stopped"}]"#),
            Reply::fails(1, "the service does not run"),
        ],
    );
    let daemon = world.start().await;
    let asked = json!({"runtime": "appleContainer"});
    let answer = daemon.client.command_with(RpcMethod::ContainersList, &asked).await;
    let found: ContainersListReply = read(answer.unwrap());
    assert_eq!(found.runtime, rpc::RuntimeId::AppleContainer);
    assert_eq!((found.containers.len(), &found.containers[0].status), (1, &None));
    let why = refusal(&daemon.client, RpcMethod::ContainersList, &asked).await;
    assert_eq!(why, "container: listing containers failed: the service does not run");
    runner.on("list", [Reply::fails(1, "no volumes")]);

    // Docker alone, and then nothing.
    world.outside.container_tools.lock().unwrap().truncate(1);
    let answer = daemon.client.command_with(RpcMethod::ContainersList, &asked).await;
    let found: ContainersListReply = read(answer.unwrap());
    assert_eq!(found.installed, [rpc::RuntimeId::Docker]);
    assert!(found.containers.is_empty());
    let web = ContainerRequest {
        id: "web".to_owned(),
        runtime: rpc::RuntimeId::AppleContainer,
    };
    let why = refusal(&daemon.client, RpcMethod::ContainerStop, &web).await;
    assert_eq!(why, "Apple container is not installed");
    world.outside.container_tools.lock().unwrap().clear();
    let found = list(&daemon).await;
    assert_eq!((found.runtime, found.installed), (rpc::RuntimeId::Docker, Vec::new()));
    let why = refusal(&daemon.client, RpcMethod::ContainerStart, &container(WEB)).await;
    assert_eq!(why, "Docker is not installed");
    let volume = VolumeDeleteRequest {
        name: "data".to_owned(),
        runtime: rpc::RuntimeId::Docker,
    };
    let why = refusal(&daemon.client, RpcMethod::VolumeDelete, &volume).await;
    assert_eq!(why, "Docker is not installed");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn volumes_that_cannot_be_listed_are_no_empty_list() {
    let world = World::empty();
    let runner = with_tools(&world);
    runner.on(
        "volume",
        [Reply::fails(1, "https://me:pw@registry.example.com/x is down")],
    );
    let daemon = world.start().await;
    let why = refusal(&daemon.client, RpcMethod::ContainersList, &json!({})).await;
    assert_eq!(
        why,
        "docker: listing volumes failed: https://registry.example.com/[REDACTED] is down"
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn one_of_the_users_is_changed() {
    let world = World::empty();
    let runner = with_tools(&world);
    show(&runner, "db");
    runner.on("start", [Reply::says(""), Reply::fails(1, "port is taken")]);
    let daemon = world.start().await;
    for method in [
        RpcMethod::ContainerStart,
        RpcMethod::ContainerStop,
        RpcMethod::ContainerRestart,
        RpcMethod::ContainerDelete,
    ] {
        daemon.client.command_with(method, &container(WEB)).await.unwrap();
    }
    for verb in ["start", "stop", "restart", "rm"] {
        assert!(has_run(&runner, &format!("docker {verb} -- {WEB}")), "{verb}");
    }
    assert!(daemon.logged(&format!("deleted the container web ({WEB})")));
    let why = refusal(&daemon.client, RpcMethod::ContainerStart, &container(WEB)).await;
    assert_eq!(why, "docker: starting container web failed: port is taken");
    let why = refusal(&daemon.client, RpcMethod::ContainerDelete, &container("web")).await;
    assert_eq!(why, "\"web\" is not the full id of a container");

    runner.on("ls", [Reply::says(r#"{"Name":"data"}"#)]);
    let volume = |name: &str| VolumeDeleteRequest {
        name: name.to_owned(),
        runtime: rpc::RuntimeId::Docker,
    };
    let data = volume("data");
    let delete = daemon.client.command_with(RpcMethod::VolumeDelete, &data);
    delete.await.unwrap();
    assert!(has_run(&runner, "docker volume rm -- data"));
    let why = refusal(&daemon.client, RpcMethod::VolumeDelete, &volume("logs")).await;
    assert_eq!(why, "there is no volume logs any more");
    daemon.end().await.unwrap();
}

/// Swift's app stops and removes it all the same, and the job fails.
#[tokio::test]
async fn an_instance_of_the_fleet_is_left_to_the_fleet() {
    let world = World::new();
    world.wait_for_jobs(1);
    let runner = with_tools(&world);
    let daemon = world.start().await;
    let status = daemon
        .until_status("an instance", |status| !status.records.is_empty())
        .await;
    let name = status.records[0].id.clone();
    show(&runner, &name);
    assert_eq!(managed(&list(&daemon).await), [name.as_str()]);
    for method in [
        RpcMethod::ContainerStart,
        RpcMethod::ContainerStop,
        RpcMethod::ContainerRestart,
        RpcMethod::ContainerDelete,
    ] {
        let why = refusal(&daemon.client, method, &container(OURS)).await;
        assert!(why.starts_with(&name) && why.contains("delete_vm"), "{why}");
    }
    assert!(!runner.calls().iter().any(|call| call.contains(&OURS.to_owned())));
    daemon.end().await.unwrap();
}

/// Also while no fleet can be made of the config, as after an update that it does not load with.
#[tokio::test]
async fn the_file_of_the_fleet_counts_without_a_fleet() {
    let world = World::empty();
    let runner = with_tools(&world);
    show(&runner, "kinhin-1");
    let record = json!({
        "id": "kinhin-1", "phase": "busy", "createdAt": 0, "updatedAt": 0, "runtime": "docker", "pool": "large"
    });
    let daemon = world.start().await;
    let state = world.paths().state();
    std::fs::create_dir_all(&state).unwrap();
    std::fs::write(state.join("fleet.json"), json!([record]).to_string()).unwrap();
    let found = list(&daemon).await;
    assert_eq!(managed(&found), ["kinhin-1"]);
    assert_eq!(found.containers[1].pool.as_deref(), Some("large"));
    let why = refusal(&daemon.client, RpcMethod::ContainerStop, &container(OURS)).await;
    assert!(why.contains("delete_vm"), "{why}");

    // Who cannot tell changes nothing.
    std::fs::write(state.join("fleet.json"), "{").unwrap();
    assert_eq!(managed(&list(&daemon).await), [""; 0]);
    assert!(daemon.logged("cannot tell which containers are kinhin's"));
    let why = refusal(&daemon.client, RpcMethod::ContainerStop, &container(WEB)).await;
    assert!(why.contains("fleet.json"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_container_of_a_task_is_left_to_the_task() {
    // No name of a task: the daemon removes what a dead process left of those by itself, at any moment.
    const LEASED: &str = "kinhin-1";
    let world = World::empty();
    let runner = with_tools(&world);
    show(&runner, LEASED);
    let daemon = world.start().await;
    let workshop = world.workshop().0;
    let folder = world.paths().state().join("instances");
    let ledger = InstanceLedger::new(folder.clone(), workshop.os.clone(), workshop.log);
    let lease = Lease {
        name: LEASED.to_owned(),
        runtime: RuntimeId::Docker,
        is_mac_os: false,
        since: Timestamp::from_unix_seconds(0.0).unwrap(),
    };
    ledger.hold(&lease).unwrap();
    assert_eq!(managed(&list(&daemon).await), [LEASED]);
    let why = refusal(&daemon.client, RpcMethod::ContainerDelete, &container(OURS)).await;
    assert!(why.contains("task_cancel"), "{why}");

    // Whoever ran it is gone, so nobody else removes it now.
    drop(ledger);
    assert_eq!(managed(&list(&daemon).await), [LEASED]);
    let ours = container(OURS);
    let delete = daemon.client.command_with(RpcMethod::ContainerDelete, &ours);
    delete.await.unwrap();
    assert!(has_run(&runner, &format!("docker rm -- {OURS}")));

    // Whichever look at the records fails, nothing is changed.
    for nth in [1, 2] {
        world
            .os
            .fail_for(&folder.join("leases"), Call::ReadDir, nth, ErrorKind::Other);
        let why = refusal(&daemon.client, RpcMethod::ContainerDelete, &container(OURS)).await;
        assert!(why.contains("ledger"), "{why}");
    }

    std::fs::remove_dir_all(&folder).unwrap();
    std::fs::write(&folder, "no folder").unwrap();
    let why = refusal(&daemon.client, RpcMethod::ContainerDelete, &container(OURS)).await;
    assert!(why.contains("ledger"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_look_for_the_tools_that_breaks_down_is_a_refusal() {
    let world = World::empty();
    let runner = with_tools(&world);
    let daemon = world.start().await;
    world.outside.panics.store(true, Ordering::SeqCst);
    refusal(&daemon.client, RpcMethod::ContainersList, &json!({})).await;
    refusal(&daemon.client, RpcMethod::ContainerStop, &container(WEB)).await;
    assert!(runner.calls().is_empty());
    world.outside.panics.store(false, Ordering::SeqCst);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_mac_has_apples_tool_too() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let mut machine = this_machine(&world, &workshop, Arc::new(FakeRunner::new()));
    let folder = world.folder.path().join("bin");
    std::fs::create_dir(&folder).unwrap();
    machine.path = Some(folder.clone().into());
    install(&folder, "container");
    machine.docker = Some(install(&folder, "docker"));
    let on = |os| -> Vec<_> {
        let tools = machine.container_tools_on(os);
        tools.iter().map(ContainerTool::runtime).collect()
    };
    assert_eq!(on(HostOs::MacOs), [RuntimeId::Docker, RuntimeId::AppleContainer]);
    assert_eq!(on(HostOs::Linux), [RuntimeId::Docker]);
}
