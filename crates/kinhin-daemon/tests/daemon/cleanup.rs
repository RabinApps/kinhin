//! `CleanupPlanTests`. Everything here is in the folder of the test.

use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_daemon::{Cleanup, CleanupPlan, CleanupTargets, DaemonLock, Doorway as _, LeftInstance, lock_path};
use kinhin_domain::{InstanceId, InstanceNaming, InstanceState, RuntimeId, Timestamp};
use kinhin_runtimes::{ContainerTool, InstanceLedger, Lease, Services, Tool};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use serde_json::{Value, json};

use crate::images::{has_call, made_for_projects, vms, with_tart, with_vms};
use crate::world::{Door, World};

const RUNNER: &str = "kinhin-1797000000-00000001";
const OTHER: &str = "kinhin-1797000000-00000002";
const TASK: &str = "kinhintask-1797000000-00000003";
const SCRATCH: &str = "kinhin-prepare-tmp-1797000000-00000004";
const PROJECT: &str = "vm-p0123456789abcdef";

const INSTANCES: CleanupTargets = CleanupTargets {
    instances: true,
    images: false,
    cache: false,
};
const IMAGES: CleanupTargets = CleanupTargets {
    instances: false,
    images: true,
    cache: false,
};
const CACHE: CleanupTargets = CleanupTargets {
    instances: false,
    images: false,
    cache: true,
};

fn cleanup(world: &World) -> Cleanup {
    Cleanup {
        workshop: world.workshop().0,
        daemon: Door(world.door.clone()).client(),
    }
}

fn id(name: &str) -> InstanceId {
    let naming = [InstanceNaming::default(), InstanceNaming::tasks()];
    let mut ids = naming.iter().filter_map(|naming| naming.instance_id(name).ok());
    ids.next().unwrap()
}

fn put(runtime: &FakeRuntime, name: &str) {
    runtime.set_state(&id(name), InstanceState::Running);
}

fn torn_down(runtime: &FakeRuntime) -> Vec<String> {
    runtime.control().subjects(RuntimeOperation::Teardown)
}

fn record(name: &str, runtime: &str) -> Value {
    json!({"id": name, "phase": "busy", "createdAt": 0, "updatedAt": 0, "runtime": runtime})
}

/// Five bytes that some job downloaded.
fn keep(world: &World, file: &str) {
    std::fs::create_dir_all(world.file(file).parent().unwrap()).unwrap();
    world.write(file, "12345");
}

/// What the fleet wrote down.
fn note(world: &World, records: &[Value]) {
    std::fs::create_dir_all(world.file("state")).unwrap();
    world.write("state/fleet.json", json!(records).to_string());
}

fn ledger(world: &World) -> InstanceLedger {
    let workshop = world.workshop().0;
    InstanceLedger::new(world.file("state/instances"), workshop.os, workshop.log)
}

/// What a process wrote down that is gone if the ledger is.
fn lease(ledger: &InstanceLedger, name: &str) {
    let lease = Lease {
        name: name.to_owned(),
        runtime: RuntimeId::Docker,
        is_mac_os: false,
        since: Timestamp::from_unix_seconds(0.0).unwrap(),
    };
    ledger.hold(&lease).unwrap();
}

fn names(plan: &CleanupPlan) -> Vec<&str> {
    plan.instances.iter().map(|instance| instance.name.as_str()).collect()
}

#[tokio::test]
async fn nothing_was_left() {
    let world = World::empty();
    let everything = CleanupTargets {
        instances: true,
        images: true,
        cache: true,
    };
    let plan = cleanup(&world).plan(everything).await.unwrap();
    assert!(plan.is_empty(), "{plan:?}");
    assert_eq!((plan.describe(true).as_str(), plan.notes.len()), ("", 0));
    assert_eq!(cleanup(&world).execute(&plan).await, Ok(Vec::new()));
}

#[tokio::test]
async fn only_instances_with_a_record_go() {
    let world = World::new();
    let (fleet, tasks) = (&world.outside.runtime, &world.outside.task_runtime);
    for name in [RUNNER, "kinhin-db", "kinhin-live"] {
        put(fleet, name);
    }
    put(tasks, TASK);
    put(&world.outside.host, OTHER);
    let mut outside = record(OTHER, "host");
    outside["outsideRunner"] = json!(true);
    // One that is gone is no leftover.
    note(
        &world,
        &[record(RUNNER, "docker"), outside, record("kinhin-gone", "docker")],
    );
    let (dead, live) = (ledger(&world), ledger(&world));
    lease(&dead, TASK);
    lease(&live, "kinhin-live");
    drop(dead);

    let cleanup = cleanup(&world);
    let plan = cleanup.plan(INSTANCES).await.unwrap();
    let left = |name: &str, runtime, keeps_runner_outside| LeftInstance {
        name: name.to_owned(),
        runtime,
        keeps_runner_outside,
    };
    let expected = [
        left(RUNNER, RuntimeId::Docker, false),
        left(OTHER, RuntimeId::Host, true),
        left(TASK, RuntimeId::Docker, false),
    ];
    assert_eq!(plan.instances, expected);
    let [stray] = plan.notes.as_slice() else {
        panic!("{plan:?}");
    };
    assert!(
        stray.starts_with("named like instances") && stray.ends_with(": kinhin-db"),
        "{stray}"
    );
    let text = format!(
        "would remove 2 runner instance(s): {RUNNER}, {TASK}\nwould remove 1 Bitbucket runner(s) on this machine and \
         their instances: {OTHER}"
    );
    assert_eq!(plan.describe(false), text);
    assert_eq!(torn_down(fleet), [""; 0]);

    // A fault of one keeps neither the others nor its own record.
    tasks
        .control()
        .fail_next(RuntimeOperation::Teardown, || FakeError::new("stuck").into());
    let stays = cleanup.execute(&plan).await.unwrap();
    assert_eq!(stays, [format!("could not remove {TASK}: stuck")]);
    assert_eq!(torn_down(fleet), [RUNNER]);
    assert_eq!(torn_down(&world.outside.host), [OTHER]);
    let plan = cleanup.plan(INSTANCES).await.unwrap();
    assert_eq!(names(&plan), [TASK]);
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));
    let recorded = ledger(&world).recorded().unwrap();
    assert_eq!(recorded.len(), 1, "{recorded:?}");
    drop(live);
}

#[tokio::test]
async fn an_instance_that_nobody_can_look_for_is_named() {
    let world = World::new();
    put(&world.outside.runtime, RUNNER);
    // One of a build that had only Tart, which this config says nothing about.
    let mut old = record(OTHER, "tart");
    old["runtime"] = Value::Null;
    note(&world, &[record(RUNNER, "docker"), old]);
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(INSTANCES).await.unwrap();
    assert_eq!(names(&plan), [RUNNER]);
    let unseen = format!("{OTHER} may still be there: the config does not say how to look for it");
    assert_eq!(plan.notes, [unseen.as_str()]);
    let orphans = cleanup.orphans().await.unwrap();
    assert_eq!(orphans.instances, plan.instances);
    assert_eq!(orphans.unseen, [unseen.as_str()]);
    assert_eq!((orphans.scratch_vms.len(), orphans.strays.len()), (0, 0));

    let broken = || FakeError::new("no daemon").into();
    world
        .outside
        .runtime
        .control()
        .fail_always(RuntimeOperation::List, broken);
    let left = cleanup.execute(&plan).await.unwrap();
    assert_eq!(left, [format!("{RUNNER} may still be there: no daemon")]);
    assert_eq!(torn_down(&world.outside.runtime), [""; 0]);

    // `kinhin status` says the same.
    let orphans = cleanup.orphans().await.unwrap();
    assert_eq!(orphans.instances, []);
    assert_eq!(
        orphans.unseen,
        [format!("{RUNNER} may still be there: no daemon"), unseen]
    );

    // Without the records nobody knows whose they are.
    world.write("state/fleet.json", "{");
    let why = cleanup.plan(INSTANCES).await.unwrap_err();
    assert!(why.reason().contains("fleet.json"), "{}", why.reason());
    assert!(cleanup.execute(&plan).await.is_err());
}

/// Swift only says that one should stop it first.
#[tokio::test]
async fn nothing_goes_while_a_fleet_runs() {
    let world = World::new();
    world.wait_for_jobs(1);
    let cleanup = cleanup(&world);
    keep(&world, "toolchain-cache/npm/file");
    let mut planned = cleanup.plan(CACHE).await.unwrap();
    let daemon = world.start().await;
    let status = daemon
        .until_status("an instance", |status| !status.records.is_empty())
        .await;
    let name = &status.records[0].id;
    crate::world::until("the instance is there and noted", async || {
        let plan = cleanup.plan(INSTANCES).await.unwrap();
        plan.notes
            .iter()
            .any(|note| note.starts_with(&format!("the daemon looks after {name}")))
    })
    .await;
    let why = cleanup.execute(&planned).await.unwrap_err();
    assert!(why.reason().contains("kinhin stop"), "{}", why.reason());
    assert!(world.file("toolchain-cache/npm/file").exists());

    // A stopped fleet uses no cache. Its instances stay its own.
    let stop = kinhin_schema::rpc::RpcMethod::Stop;
    daemon.client.command(stop, None).await.unwrap();
    planned.instances.push(LeftInstance {
        name: RUNNER.to_owned(),
        runtime: RuntimeId::Docker,
        keeps_runner_outside: false,
    });
    let left = cleanup.execute(&planned).await.unwrap();
    assert_eq!(
        left,
        ["the instances stay: a daemon started meanwhile, and looks after them"]
    );
    assert!(!world.file("toolchain-cache/npm/file").exists());
    daemon.end().await.unwrap();
}

/// A fleet in a terminal answers nobody, but has the lock.
#[tokio::test]
async fn the_lock_of_the_daemon_is_needed() {
    let world = World::new();
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(CACHE).await.unwrap();
    let lock = DaemonLock::acquire(&*world.os, &lock_path(&world.paths())).unwrap();
    let why = cleanup.execute(&plan).await.unwrap_err();
    assert!(why.reason().contains("the fleet runs"), "{}", why.reason());
    drop(lock);
    world
        .os
        .fail(Call::TryLockExclusive, 1, std::io::ErrorKind::Unsupported);
    assert!(cleanup.execute(&plan).await.is_err());
}

#[tokio::test]
async fn the_cache_is_emptied_and_its_folders_stay() {
    let world = World::new();
    keep(&world, "toolchain-cache/npm/a/file");
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(CACHE).await.unwrap();
    assert_eq!(plan.cache_bytes, Some(5));
    assert_eq!(plan.describe(true), "removing the toolchain cache (0.0 MB)");
    assert!(world.file("toolchain-cache/npm/a/file").exists());
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));
    let folder = world.file("toolchain-cache/npm");
    assert!(folder.exists() && !folder.join("a").exists());
}

/// Swift empties whatever folder the config names. On Windows it can name none: these keys are for a Mac and take a path
/// that begins with `/`.
#[cfg(unix)]
#[tokio::test]
async fn a_folder_of_the_user_keeps_what_is_not_of_the_cache() {
    let world = World::new();
    let own = world.folder.path().join("disk");
    for file in ["p0123456789abcdef/a", "p0123456789abcdef-jobs/b", "photos/c", "d"] {
        let file = own.join(file);
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(file, "12345").unwrap();
    }
    let config = format!("{}toolchain_cache_path: '{}'\n", crate::world::CONFIG, own.display());
    world.configure(&config);
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(CACHE).await.unwrap();
    assert_eq!((plan.cache_bytes, plan.notes.len()), (Some(10), 0), "{plan:?}");
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));
    assert!(own.join("photos/c").exists() && own.join("d").exists());
    assert!(!own.join("p0123456789abcdef/a").exists() && !own.join("p0123456789abcdef-jobs/b").exists());
}

/// `CleanupPlan.swift:91` forgets those for projects, and takes one that the user made.
#[tokio::test]
async fn the_images_that_kinhin_made_go() {
    let world = World::empty();
    let tart = with_tart(&world, &["vm", PROJECT], "image: vm\n");
    made_for_projects(&world, PROJECT);
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(IMAGES).await.unwrap();
    assert_eq!(plan.images, [(RuntimeId::Tart, PROJECT.to_owned())]);
    let text = format!("would remove 1 image(s): {PROJECT} (re-create them with `kinhin image prepare`)");
    assert_eq!(plan.describe(false), text);
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));
    assert!(has_call(&tart, &["delete", PROJECT]) && !has_call(&tart, &["delete", "vm"]));
}

#[tokio::test]
async fn an_image_that_is_used_or_unknown_stays() {
    let all = || vms(&["vm", PROJECT]);
    for (answers, expected) in [
        (
            vec![all(), vms(&["vm", PROJECT, RUNNER])],
            "the image vm-p0123456789abcdef stays, because something uses it: kinhin-",
        ),
        (vec![all(), Reply::fails(1, "no answer")], "could not list the images ("),
    ] {
        let world = World::empty();
        let tart = with_vms(&world, answers, "image: vm\n");
        made_for_projects(&world, PROJECT);
        let cleanup = cleanup(&world);
        let plan = cleanup.plan(IMAGES).await.unwrap();
        let left = cleanup.execute(&plan).await.unwrap();
        assert!(left[0].starts_with(expected), "{left:?}");
        assert!(!has_call(&tart, &["delete", PROJECT]));
    }
    let world = World::empty();
    let tart = with_tart(&world, &["vm", PROJECT], "image: vm\n");
    made_for_projects(&world, PROJECT);
    tart.on("delete", [Reply::fails(1, "busy")]);
    let plan = cleanup(&world).plan(IMAGES).await.unwrap();
    let left = cleanup(&world).execute(&plan).await.unwrap();
    assert!(left[0].contains(PROJECT) && left[0].contains("busy"), "{left:?}");
}

/// Docker is only asked where it is installed.
#[tokio::test]
async fn images_of_docker_are_looked_at_too() {
    let world = World::empty();
    let tart = with_tart(&world, &["vm"], "image: vm\n");
    tart.on("images", [Reply::fails(1, "no daemon")]);
    let services = Services {
        runner: Arc::new(FakeRunner::new()),
        redactor: world.redactor.clone(),
        log: world.workshop().0.log,
    };
    let docker = ContainerTool::docker(Tool::new("docker".into(), services));
    let plan = cleanup(&world).plan(IMAGES).await.unwrap();
    assert_eq!(plan.notes, [""; 0]);
    world.outside.container_tools.lock().unwrap().push(docker);
    let plan = cleanup(&world).plan(IMAGES).await.unwrap();
    assert!(plan.notes[0].starts_with("could not list the images ("), "{plan:?}");
}

/// `testScratchVMsAreListedApart`
#[tokio::test]
async fn the_vms_of_a_killed_bake_go() {
    let world = World::empty();
    let tart = with_tart(&world, &["vm", SCRATCH], "image: vm\n");
    let runtime = Arc::new(FakeRuntime::new(RuntimeId::Tart));
    put(&runtime, SCRATCH);
    *world.outside.vms.lock().unwrap() = Some(runtime.clone());
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(INSTANCES).await.unwrap();
    assert_eq!(plan.scratch_vms, [SCRATCH]);
    let text = format!("would remove 1 leftover image-build scratch VM(s): {SCRATCH} (from a crashed or killed bake)");
    assert_eq!(plan.describe(false), text);

    // The fake one still has it.
    let left = cleanup.execute(&plan).await.unwrap();
    assert!(has_call(&tart, &["delete", SCRATCH]), "{:?}", tart.calls());
    assert!(left[0].starts_with(&format!("{SCRATCH} stay")), "{left:?}");
    runtime.set_state(&id(SCRATCH), InstanceState::Gone);
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));

    // Nobody knows is not gone.
    let broken = || FakeError::new("no answer").into();
    runtime.control().fail_always(RuntimeOperation::List, broken);
    assert_eq!(cleanup.execute(&plan).await.unwrap().len(), 1);
}

#[tokio::test]
async fn a_config_that_does_not_load_is_no_reason_to_stop() {
    let world = World::new();
    keep(&world, "toolchain-cache/npm/file");
    world.configure("accounts: [");
    let plan = cleanup(&world).plan(CACHE).await.unwrap();
    assert!(plan.notes[0].starts_with("config.yaml does not load ("), "{plan:?}");
    assert_eq!(plan.cache_bytes, Some(5));
}

/// A daemon without a fleet has no instances, and a script can clean up beside it.
#[tokio::test]
async fn a_daemon_without_a_fleet_is_in_nobodys_way() {
    let world = World::empty();
    keep(&world, "toolchain-cache/npm/file");
    let daemon = world.start().await;
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(INSTANCES).await.unwrap();
    assert!(plan.is_empty() && plan.notes.is_empty(), "{plan:?}");
    let plan = cleanup.plan(CACHE).await.unwrap();
    assert_eq!(cleanup.execute(&plan).await, Ok(Vec::new()));
    assert!(!world.file("toolchain-cache/npm/file").exists());
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_look_that_breaks_down_is_a_refusal() {
    let world = World::empty();
    let tart = with_tart(&world, &["vm", PROJECT], "image: vm\n");
    made_for_projects(&world, PROJECT);
    let cleanup = cleanup(&world);
    let plan = cleanup.plan(IMAGES).await.unwrap();
    world.outside.panics.store(true, Ordering::SeqCst);
    assert!(cleanup.plan(IMAGES).await.is_err());
    assert!(cleanup.execute(&plan).await.is_err());
    assert!(!has_call(&tart, &["delete", PROJECT]));
}

/// Whatever the disk refuses, an instance that stays is never passed over in silence.
#[tokio::test]
async fn a_disk_that_fails_loses_no_instance() {
    let mut refused = 0;
    for call in [Call::ReadDir, Call::Open, Call::Read, Call::TryLockExclusive] {
        for nth in 1..=6 {
            let world = World::new();
            let tasks = &world.outside.task_runtime;
            put(tasks, TASK);
            let dead = ledger(&world);
            lease(&dead, TASK);
            drop(dead);
            let cleanup = cleanup(&world);
            let plan = cleanup.plan(INSTANCES).await.unwrap();
            assert_eq!(names(&plan), [TASK]);
            world.os.fail(call, nth, std::io::ErrorKind::Other);
            let done = cleanup.execute(&plan).await;
            refused += usize::from(done.is_err());
            let is_silent = done == Ok(Vec::new());
            assert_eq!(torn_down(tasks).is_empty(), !is_silent, "{call:?} {nth}: {done:?}");
        }
    }
    assert!(refused >= 3, "{refused}");
}
