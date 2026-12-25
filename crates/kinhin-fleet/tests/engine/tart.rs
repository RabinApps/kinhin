//! Jobs in the VMs of Tart. `StrictRefusalEngineTests`, `RuntimeRoutingTests` and `ContainerPoolImageTests` for what the
//! engine does with them.

use std::collections::BTreeSet;
use std::sync::atomic::Ordering;

use kinhin_domain::{InstanceState, Runtime as _, RuntimeId, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup, World, old};

scenarios!(
    a_strict_job_gets_a_vm_of_its_own,
    a_mac_runs_two_macos_vms_at_most,
    a_vm_without_an_image_is_not_started,
    a_vm_from_before_is_adopted,
    an_old_server_gets_no_strict_vm,
    an_old_server_is_noticed_before_a_vm_registers,
);

const TART: &str = "runtimes: {default: tart}\nimage: base";

async fn vms(world: &World) -> Vec<String> {
    let ids = world.tart().fake.existing_instance_ids().await.unwrap();
    ids.iter().map(ToString::to_string).collect()
}

async fn a_strict_job_gets_a_vm_of_its_own(mode: Mode) {
    let world = Setup::new(mode).tart(TART).start().await;
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(vms(&world).await, std::slice::from_ref(&name));
    assert_eq!(world.containers().await, [""; 0]);
    let status = world.engine.status();
    assert_eq!(status.runtime, RuntimeId::Tart);
    assert_eq!(status.queued_jobs[0].pool, RuntimeId::Tart);
    let record = &status.records[0];
    assert_eq!(
        (record.isolation.as_deref(), record.softnet),
        (Some("strict"), Some(true))
    );
    assert_eq!(
        (record.cpus, record.memory_gb, record.runners),
        (Some(4), Some(8), Some(1))
    );

    let control = world.tart().fake.control();
    control.fail_next(RuntimeOperation::Usage, || FakeError::new("no ps").into());
    world.engine.usage().await;
    assert!(world.logged("Tart stats unavailable: no ps"));
    world.forge().queue(0);
    world.stop_clean().await;
    assert_eq!(vms(&world).await, [""; 0]);
}

async fn a_mac_runs_two_macos_vms_at_most(mode: Mode) {
    let linux = "runtimes: {default: tart}\nimage: base\nbase_image: 'ghcr.io/cirruslabs/ubuntu:latest'\nvm: {cpu: 2}";
    for (tart, most) in [(TART, 2), (linux, 4)] {
        let shared = "isolation: shared\nmax_runners: 4";
        let world = Setup::new(mode).tart(tart).config(shared).start().await;
        world.forge().queue(5);
        world.until_phase(VmPhase::Ready, most).await;
        world.passes(3).await;
        assert_eq!(vms(&world).await.len(), most, "{tart}");
        assert_eq!(world.engine.status().records[0].softnet, Some(false));
        world.forge().queue(0);
        world.stop_clean().await;
    }
}

async fn a_vm_without_an_image_is_not_started(mode: Mode) {
    let world = Setup::new(mode).tart(TART).config("isolation: shared").build();
    *world.tart().without_image.lock().unwrap() = Some(BTreeSet::from(["base".to_owned()]));
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let alert = world.until_alert("tart-image").await;
    assert_eq!(
        alert,
        "Tart VMs are held: the image base is not on this Mac, and this version cannot make it. Prepare it with the \
         Swift engine (kinhin image prepare), or set `image:` to one that `tart list` shows; their jobs wait"
    );
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    assert!(world.alert("spawn-backoff").is_none());
    let said = || {
        let log = world.log.recent(5_000);
        log.iter().filter(|entry| entry.message == alert).count()
    };
    assert_eq!(said(), 1);
    if mode == Mode::Threads {
        // The next look is a minute away.
        world.engine.stop().await;
        return;
    }
    // Still not there, which is no news. Then nobody can tell, and then it is there.
    world.passes(8).await;
    assert_eq!((world.names().len(), said()), (0, 1));
    *world.tart().without_image.lock().unwrap() = None;
    world.until_so("a VM", |status| !status.records.is_empty()).await;
    assert!(world.logged("Tart image list failed: no list"));
    assert!(world.alert("tart-image").is_none());
    *world.tart().without_image.lock().unwrap() = Some(BTreeSet::new());
    world.until_one(VmPhase::Ready).await;
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_vm_from_before_is_adopted(mode: Mode) {
    let world = Setup::new(mode).tart(TART).config("isolation: shared").build();
    world.tart().fake.set_state(&old(), InstanceState::Running);
    world.leave(VmPhase::Ready, |record| record.set_runtime_id(Some(RuntimeId::Tart)));
    world.docker().teardown(&old()).await.unwrap();
    world.forge().set_runner(old().as_str(), true, false);
    // It serves on while there is work for it.
    world.forge().queue(1);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Ready).await, old().as_str());
    world.passes(2).await;
    assert_eq!(vms(&world).await, [old().as_str()]);
    world.forge().queue(0);
    world.stop_clean().await;

    // The same record on a machine that has no VMs.
    let world = Setup::new(mode).config("isolation: shared").build();
    world.leave(VmPhase::Ready, |record| record.set_runtime_id(Some(RuntimeId::Tart)));
    world.docker().teardown(&old()).await.unwrap();
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.passes(1).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

/// A job in a VM can be root, so it reads whatever its runner can.
async fn an_old_server_gets_no_strict_vm(mode: Mode) {
    let world = Setup::new(mode).tart(TART).build();
    world.forge().fake().set_limited_to_one_job(Some(false));
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let alert = world.until_alert("isolation").await;
    assert!(alert.starts_with("isolation: strict refuses accounts.main"), "{alert}");
    world.passes(3).await;
    assert_eq!(world.names(), [""; 0]);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn an_old_server_is_noticed_before_a_vm_registers(mode: Mode) {
    let world = Setup::new(mode).tart(TART).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    // Its next answer about its release is another one.
    world.forge().is_downgraded.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_alert("isolation").await;
    world.until_so("nothing", |status| status.records.is_empty()).await;
    assert_eq!(world.tart().fake.scripts(), [""; 0]);
    world.forge().queue(0);
    world.stop_clean().await;
}
