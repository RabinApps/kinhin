//! Jobs in Hyper-V VMs. What Windows is asked for, and what runs in them, has its tests in `kinhin-runtimes` and
//! `kinhin-bootstrap`.

use kinhin_domain::{IsolationMode, RuntimeId, ShellResult, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup};

scenarios!(
    a_job_gets_a_vm,
    a_vm_that_does_not_start_is_replaced,
    a_runner_that_cannot_register_leaves_no_vm,
    strict_starts_no_vm,
);

#[tokio::test(start_paused = true)]
async fn vms_that_cannot_be_measured_are_named() {
    let world = Setup::new(Mode::Paused)
        .hyperv()
        .config("isolation: shared")
        .start()
        .await;
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    let control = world.hyperv().fake.control();
    control.fail_always(RuntimeOperation::Usage, || FakeError::new("down").into());
    assert!(world.engine.usage().await.by_instance.is_empty());
    assert!(world.logged("Hyper-V stats unavailable: down"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_job_gets_a_vm(mode: Mode) {
    let world = Setup::new(mode).hyperv().config("isolation: shared").start().await;
    world.forge().queue_labeled(&["self-hosted windows kinhin-hyperv"]);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(world.vms_of_windows().await, std::slice::from_ref(&name));
    assert_eq!(world.containers().await, [""; 0]);
    assert_eq!(world.engine.status().queued_jobs[0].pool, RuntimeId::HyperV);
    assert_eq!(*world.hyperv().modes.lock().unwrap(), [IsolationMode::Shared]);

    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.forge().finish_job(&name, true);
    world
        .until_so("the VM is gone", |status| status.records.is_empty())
        .await;
    world.stop_clean().await;
}

async fn a_vm_that_does_not_start_is_replaced(mode: Mode) {
    let world = Setup::new(mode).hyperv().config("isolation: shared").build();
    let failure = || FakeError::new("the base disk is in use").into();
    let control = world.hyperv().fake.control();
    control.fail_next(RuntimeOperation::Provision, failure);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    assert!(world.logged("the base disk is in use"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_runner_that_cannot_register_leaves_no_vm(mode: Mode) {
    let world = Setup::new(mode).hyperv().config("isolation: shared").build();
    let refused = ShellResult {
        exit_code: 1,
        stdout: String::new(),
        stderr: "the runner did not register".to_owned(),
    };
    world.hyperv().fake.respond_to("register", refused);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world
        .until_so("a failure", |_| world.logged("the runner did not register"))
        .await;
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn strict_starts_no_vm(mode: Mode) {
    let world = Setup::new(mode).hyperv().config("isolation: strict").start().await;
    let alert = world.until_alert("isolation").await;
    assert!(
        alert.contains("isolation: strict refuses accounts.main, hyperv;"),
        "{alert}"
    );
    world.forge().queue(1);
    world.passes(3).await;
    assert_eq!(world.vms_of_windows().await, [""; 0]);
    world.stop_clean().await;
}
