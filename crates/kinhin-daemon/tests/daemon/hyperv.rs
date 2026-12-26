//! The Hyper-V VMs of a config, on a machine that says it runs Windows. What Windows is asked for has its tests in
//! `kinhin-runtimes`.

use std::io::ErrorKind;
use std::sync::Arc;

use kinhin_core::paths::Platform;
use kinhin_daemon::{DiskError, NewDisk};
use kinhin_domain::{
    CategorizedError as _, ErrorCategory, HostFacts, HostOs, Runtime, RuntimeHealth, RuntimeId, Secret,
};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{DoctorReply, RpcMethod};
use kinhin_testkit::command::FakeRunner;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::FakeRuntime;
use tokio_util::sync::CancellationToken;

use crate::machine::this_machine;
use crate::world::{World, ask, until};

const CONFIG: &str = "accounts: [{name: github, forge: github, scope: acme/api}]
hyperv: {image: 'C:\\VMs\\base.vhdx', user: runner, cpus: 2, memory_gb: 4}
isolation: shared
image_updates: {mode: off}
";
const PASSWORD: &str = "a pass phrase";

/// A Windows PC with Hyper-V, and with the password of the VMs in its store.
fn world() -> World {
    let mut world = World::empty();
    world.configure(CONFIG);
    let windows = HostFacts {
        os: HostOs::Windows,
        ..*world.machine.lock().unwrap()
    };
    *world.machine.lock().unwrap() = windows;
    *world.outside.hyperv.lock().unwrap() = Some(Arc::new(FakeRuntime::new(RuntimeId::HyperV)));
    world.environment.extend([
        ("KINHIN_TOKEN_GITHUB", "a-stored-token".to_owned()),
        ("KINHIN_TOKEN_HYPERV_GUEST", PASSWORD.to_owned()),
    ]);
    world
}

#[tokio::test]
async fn a_job_runs_in_a_vm() {
    let world = world();
    let daemon = world.start().await;
    daemon.client.command(RpcMethod::Start, None).await.unwrap();
    world.wait_for_jobs(1);
    daemon
        .until_status("a runner", |status| !status.records.is_empty())
        .await;
    let password = world.outside.guest_password.lock().unwrap().clone().unwrap();
    assert_eq!(password.expose(), PASSWORD);
    let machines = world.outside.hyperv.lock().unwrap().clone().unwrap();
    until("a VM", async || {
        machines.existing_instance_ids().await.unwrap().len() == 1
    })
    .await;
    world.wait_for_jobs(0);
    daemon.client.command(RpcMethod::Stop, None).await.unwrap();
    assert!(machines.existing_instance_ids().await.unwrap().is_empty());
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn without_the_password_there_is_no_fleet() {
    let mut world = world();
    world.environment.pop();
    let daemon = world.start().await;
    let status = daemon.status().await;
    assert!(status.last_error.unwrap().contains("run `kinhin auth set --hyperv`"));
    let doctor: DoctorReply = ask(&daemon.client, RpcMethod::Doctor).await;
    let row = |id: &str| doctor.checks.iter().find(|row| row.id == id).unwrap();
    assert!(row("hyperv").ok);
    assert!(!row("hyperv-password").ok);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_password_can_have_spaces_but_no_line_breaks() {
    let world = world();
    let (workshop, _writer) = world.workshop();
    for wrong in ["", "a\nb"] {
        let refused = workshop.store_guest_password(&SecretText::new(wrong.to_owned())).await;
        assert!(refused.unwrap_err().reason().contains("no line breaks"), "{wrong:?}");
    }
    let password = SecretText::new(" a b ".to_owned());
    let place = workshop.store_guest_password(&password).await.unwrap();
    assert!(!place.is_empty());
}

#[tokio::test]
async fn the_vms_are_looked_at_when_they_are_used() {
    let world = world();
    let (workshop, _writer) = world.workshop();
    let found = workshop.runtimes_overview(true).await.unwrap();
    assert_eq!(found.default, RuntimeId::HyperV);
    assert_eq!(found.health.get(&RuntimeId::HyperV), Some(&RuntimeHealth::Ready));
    // It is not there on this machine after all.
    *world.outside.hyperv.lock().unwrap() = None;
    let found = workshop.runtimes_overview(true).await.unwrap();
    assert!(!found.health.contains_key(&RuntimeId::HyperV));
}

#[tokio::test]
async fn a_windows_pc_has_the_vms_of_the_config_and_those_that_are_left() {
    let world = world();
    let (workshop, _writer) = world.workshop();
    let runner = Arc::new(FakeRunner::new());
    let machine = this_machine(&world, &workshop, Arc::clone(&runner));
    let config = workshop.config().unwrap();
    let password = || Arc::new(|| Ok(Some(Secret::new(PASSWORD.to_owned()))));
    let on = |os, config| machine.hyperv_on(os, config, password());
    assert!(on(HostOs::Linux, Some(&config)).is_none());
    assert_eq!(on(HostOs::Windows, Some(&config)).unwrap().id(), RuntimeId::HyperV);
    // Nobody ever had a VM here.
    assert!(on(HostOs::Windows, None).is_none());
    std::fs::create_dir(machine.support.join("hyperv")).unwrap();
    assert!(on(HostOs::Windows, None).is_some());
}

fn new_disk() -> NewDisk {
    NewDisk {
        installer: "windows.iso".into(),
        edition: None,
        disk_gb: 128,
        script: None,
    }
}

#[tokio::test]
async fn a_new_disk_gets_the_account_of_the_config_and_the_stored_password() {
    let world = world();
    let (workshop, _writer) = world.workshop();
    let (disk, cancel) = (new_disk(), CancellationToken::new());
    let made = workshop.make_hyperv_disk("new.vhdx".to_owned(), &disk, &cancel).await;
    let section = made.unwrap();
    assert_eq!(
        (&*section.image, &*section.user, section.cpus),
        ("new.vhdx", "runner", 2)
    );
    let used = || world.outside.guest_password.lock().unwrap().clone().unwrap();
    assert_eq!(used().expose(), PASSWORD);

    let failed = workshop
        .make_hyperv_disk(String::new(), &disk, &cancel)
        .await
        .unwrap_err();
    assert!(matches!(failed, DiskError::Runtime(_)));
    assert_eq!(failed.category(), ErrorCategory::Other);
}

#[tokio::test]
async fn a_disk_without_a_stored_password_gets_a_new_one() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let (disk, cancel) = (new_disk(), CancellationToken::new());
    let make = async || workshop.make_hyperv_disk("new.vhdx".to_owned(), &disk, &cancel).await;
    assert_eq!(make().await.unwrap().user, "kinhin");
    let used = || world.outside.guest_password.lock().unwrap().clone().unwrap();
    let first = used();
    assert!(first.expose().len() == 28 && first.expose().ends_with("-aA1"));
    // It is stored, so the next disk has the same.
    make().await.unwrap();
    assert_eq!(used().expose(), first.expose());
}

#[tokio::test]
async fn a_disk_that_nobody_could_use_is_not_made() {
    let (disk, cancel) = (new_disk(), CancellationToken::new());
    let world = world();
    let make = async |world: &World| {
        let (workshop, _writer) = world.workshop();
        let made = workshop.make_hyperv_disk("new.vhdx".to_owned(), &disk, &cancel).await;
        let error = made.unwrap_err();
        assert!(world.outside.guest_password.lock().unwrap().is_none());
        (error.category(), error.to_string())
    };
    world.configure(&CONFIG.replace("user: runner", "user: administrator"));
    let (category, said) = make(&world).await;
    assert_eq!(category, ErrorCategory::Config);
    assert!(said.contains("which Windows locks"), "{said}");
    world.configure("accounts: 7");
    assert_eq!(make(&world).await.0, ErrorCategory::Config);

    let bare = World::empty();
    bare.os.fail(Call::Random, 1, ErrorKind::Other);
    let (category, said) = make(&bare).await;
    assert_eq!(category, ErrorCategory::Other);
    assert!(said.contains("no password for the disk could be made"), "{said}");
    let mut without_store = World::empty();
    without_store.environment.clear();
    without_store.platform = Platform::MacOs;
    assert!(make(&without_store).await.1.contains("cannot keep tokens"));
}
