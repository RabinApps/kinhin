//! Jobs in Windows containers. What Docker is asked for, and what runs in them, has its tests in `kinhin-runtimes` and
//! `kinhin-bootstrap`.

use kinhin_domain::{IsolationMode, RuntimeId, ShellResult, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup};

scenarios!(
    a_job_gets_a_windows_container,
    a_container_that_does_not_start_is_replaced,
    a_runner_that_cannot_register_leaves_nothing,
    strict_starts_no_windows_container,
    the_output_of_a_job_is_read_with_powershell,
);

async fn a_job_gets_a_windows_container(mode: Mode) {
    let world = Setup::new(mode).windows().config("isolation: shared").start().await;
    world.forge().queue_labeled(&["self-hosted windows x64"]);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(world.containers().await, std::slice::from_ref(&name));
    let status = world.engine.status();
    assert_eq!(status.queued_jobs[0].pool, RuntimeId::Docker);
    assert_eq!(*world.runtime.modes.lock().unwrap(), [IsolationMode::Shared]);

    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.forge().finish_job(&name, true);
    world
        .until_so("the container is gone", |status| status.records.is_empty())
        .await;
    world.stop_clean().await;
}

async fn the_output_of_a_job_is_read_with_powershell(mode: Mode) {
    let world = Setup::new(mode).windows().config("isolation: shared").build();
    world
        .docker()
        .set_live_output(&["\u{1e}KINHIN-STEP 1 1 job\nhello from Windows\n"]);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    let scripts = || world.docker().scripts();
    let is_read = || {
        scripts()
            .iter()
            .any(|script| script.contains(r"C:\gitea-runner\joblogs"))
    };
    world.until_so("the output is read", |_| is_read()).await;
    world.forge().finish_job(&name, true);
    world.stop_clean().await;
}

async fn a_container_that_does_not_start_is_replaced(mode: Mode) {
    let world = Setup::new(mode).windows().config("isolation: shared").build();
    let wrong_kind = || FakeError::new("Docker runs Linux containers").into();
    world
        .docker()
        .control()
        .fail_next(RuntimeOperation::Provision, wrong_kind);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    assert!(world.logged("Docker runs Linux containers"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_runner_that_cannot_register_leaves_nothing(mode: Mode) {
    let world = Setup::new(mode).windows().config("isolation: shared").build();
    let refused = ShellResult {
        exit_code: 1,
        stdout: String::new(),
        stderr: "the runner did not register".to_owned(),
    };
    world.docker().respond_to("register", refused);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world
        .until_so("a failure", |_| world.logged("the runner did not register"))
        .await;
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn strict_starts_no_windows_container(mode: Mode) {
    let world = Setup::new(mode).windows().config("isolation: strict").start().await;
    let alert = world.until_alert("isolation").await;
    assert!(
        alert.contains("isolation: strict refuses accounts.main, docker;"),
        "{alert}"
    );
    world.forge().queue(1);
    world.passes(3).await;
    assert_eq!(world.containers().await, [""; 0]);
    world.stop_clean().await;
}
