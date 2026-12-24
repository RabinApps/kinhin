//! The real collaborators, as far as they work without a Docker and a forge.

use std::sync::Arc;

use kinhin_daemon::{Outside, ThisMachine};
use kinhin_domain::RuntimeId;
use kinhin_testkit::os::FaultyOs;

use crate::world::{CONFIG, World};

#[tokio::test]
async fn a_daemon_can_be_made_for_this_machine() {
    let world = World::empty();
    let sandboxed = CONFIG.replace("max_slots: 20", "max_slots: 20, runtime_sandbox: gvisor");
    world.configure(&sandboxed);
    let (mut workshop, _writer) = world.workshop();
    let machine = ThisMachine {
        support: world.folder.path().to_owned(),
        home: workshop.home.clone(),
        path: None,
        docker: None,
        temporary_directory: world.folder.path().to_owned(),
        os: Arc::new(FaultyOs::new()),
        clock: workshop.clock.clone(),
        log: workshop.log.clone(),
        redactor: workshop.redactor.clone(),
        naming: workshop.naming.clone(),
    };
    assert_eq!(machine.free_disk_gb() > 0, machine.resources().free_disk_gb > 0);
    workshop.outside = Arc::new(machine);
    let built = workshop.engine().await.unwrap();
    assert_eq!(built.parts.runtime.id(), RuntimeId::Docker);
    assert!(!built.engine.status().running);
    let _ = (built.parts.free_disk_gb)();
}
