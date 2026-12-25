//! Where jobs run and how large the instances are, for `kinhin runtimes` and `kinhin status`.

use std::sync::atomic::Ordering;

use kinhin_config::NewSize;
use kinhin_daemon::{ContainerFindings, SetupError};
use kinhin_domain::{RuntimeHealth, RuntimeId};

use crate::world::{CONFIG, World};

#[tokio::test]
async fn every_runtime_that_can_be_there_is_looked_at() {
    let world = World::new();
    *world.outside.container.lock().unwrap() = Some(ContainerFindings {
        program: None,
        health: RuntimeHealth::Broken("it sleeps".to_owned()),
        blocked: None,
        has_kernel: false,
        missing_images: None,
    });
    let (workshop, _) = world.workshop();
    let found = workshop.runtimes_overview(true).await.unwrap();
    assert_eq!(found.default, RuntimeId::Docker);
    let places: Vec<_> = found.places.iter().map(|place| place.runtime).collect();
    assert_eq!(places, [RuntimeId::Docker]);
    // Tart is on no such machine, and nothing runs on the machine itself.
    let health: Vec<_> = found.health.into_iter().collect();
    let sleeps = RuntimeHealth::Broken("it sleeps".to_owned());
    assert_eq!(health.len(), 2);
    assert!(health.contains(&(RuntimeId::Docker, RuntimeHealth::Ready)));
    assert!(health.contains(&(RuntimeId::AppleContainer, sleeps)));
    let quick = workshop.runtimes_overview(false).await.unwrap();
    assert!(quick.health.is_empty());
}

#[tokio::test]
async fn the_machine_itself_is_looked_at_when_a_route_leads_there() {
    let world = World::new();
    let route = "routes: [{pattern: acme/api, runtime: host, consent: true}], default: docker";
    world.configure(&CONFIG.replace("default: docker", route));
    let (workshop, _) = world.workshop();
    let found = workshop.runtimes_overview(true).await.unwrap();
    let places: Vec<_> = found.places.iter().map(|place| place.runtime).collect();
    assert_eq!(places, [RuntimeId::Docker, RuntimeId::Host]);
    assert!(found.health.contains_key(&RuntimeId::Host));
}

#[tokio::test]
async fn a_job_can_ask_for_the_labels_of_a_runtime() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let config = workshop.config().unwrap();
    let (default, docker) = workshop.offers(&config, RuntimeId::Docker).unwrap();
    assert_eq!((default, docker.len()), (RuntimeId::Docker, 1));
    assert!(docker[0].labels.contains(&"kinhin-docker".to_owned()), "{docker:?}");
    assert_eq!(docker[0].labels, docker[0].registered);
    let (_, vms) = workshop.offers(&config, RuntimeId::Tart).unwrap();
    assert!(vms.is_empty());
    world.configure(&format!("{CONFIG}warm_pool: 2\n"));
    let config = workshop.config().unwrap();
    workshop.offers(&config, RuntimeId::Docker).unwrap_err();
}

#[tokio::test]
async fn a_config_that_cannot_be_used_is_an_error() {
    let world = World::empty();
    let (workshop, _) = world.workshop();
    let missing = workshop.runtimes_overview(true).await.unwrap_err();
    assert!(matches!(missing, SetupError::NoConfig(_)), "{missing}");
    world.configure("nonsense: 1\n");
    workshop.runtimes_overview(true).await.unwrap_err();
    // It loads, but no fleet can come of it.
    world.configure(&CONFIG.replace("docker: {image: runner, max_slots: 20}\n", ""));
    workshop.runtimes_overview(true).await.unwrap_err();
    world.configure(&format!("{CONFIG}warm_pool: 2\n"));
    let gap = workshop.runtimes_overview(true).await.unwrap_err();
    assert!(gap.to_string().contains("warm_pool"), "{gap}");
    // Nobody has to have an account to see where jobs would run.
    world.configure(CONFIG.split_once('\n').unwrap().1);
    let found = workshop.runtimes_overview(false).await.unwrap();
    assert!(found.config.accounts.is_empty() && found.places.len() == 1);
    world.configure(CONFIG);
    world.outside.panics.store(true, Ordering::SeqCst);
    let broken = workshop.runtimes_overview(false).await.unwrap_err();
    assert!(matches!(broken, SetupError::Broken(_)), "{broken}");
}

#[tokio::test]
async fn instances_get_another_size_or_nothing_changes() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let size = |cpus| NewSize {
        cpus: Some(cpus),
        memory_gb: Some(3),
    };
    let docker = RuntimeId::Docker;
    workshop.resize_instances(docker, None, size(2)).await.unwrap();
    let config = workshop.config().unwrap();
    let docker_now = config.docker.as_ref().unwrap();
    assert_eq!((docker_now.cpus, docker_now.memory_gb), (2, 3));
    let room = workshop.room(&config).unwrap();
    assert_eq!((room.runners_each, room.vm_memory_gb), (1, None));

    let before = std::fs::read_to_string(world.file("config.yaml")).unwrap();
    for (runtime, pool, size) in [
        (docker, None, size(0)),
        (docker, None, NewSize::default()),
        (docker, Some("big"), size(1)),
        (RuntimeId::Host, None, size(1)),
    ] {
        let pool = pool.map(str::to_owned);
        workshop.resize_instances(runtime, pool, size).await.unwrap_err();
    }
    assert_eq!(std::fs::read_to_string(world.file("config.yaml")).unwrap(), before);
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    let missing = workshop.resize_instances(docker, None, size(2)).await.unwrap_err();
    assert!(missing.reason().contains("config not found"), "{}", missing.reason());
}
