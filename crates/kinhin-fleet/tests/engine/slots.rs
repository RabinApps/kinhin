//! The fleet and the tasks share the room on a machine. `SharedSlotsEngineTests`.

use std::sync::atomic::Ordering;

use kinhin_domain::{InstanceNaming, RuntimeId, Timestamp, VmPhase};
use kinhin_runtimes::{Blockage, InstanceLedger, Lease, SlotLimits, TASK_INSTANCE_PREFIX};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, NOW, OLD, Setup, World};

scenarios!(
    a_task_takes_room_from_the_fleet,
    a_fleet_that_waits_is_before_a_task_that_comes_later,
    a_fleet_that_starts_nothing_leaves_the_line,
    the_instances_of_the_fleet_count_for_tasks,
    tasks_in_macos_vms_keep_the_fleet_from_a_third,
    a_runner_on_the_machine_itself_takes_no_room,
    an_idle_instance_goes_for_a_task_that_waits,
    a_busy_instance_ends_its_job_first,
    a_runner_that_just_got_a_job_stays_and_the_next_one_goes,
    a_warm_vm_goes_before_an_idle_runner,
    a_linux_vm_does_not_help_a_task_that_needs_macos,
    a_ledger_that_cannot_be_written_starts_nothing,
    the_next_engine_goes_on_with_the_ledger,
    what_a_dead_engine_left_is_dropped,
);

const TWO: &str = "isolation: shared\nmax_runners: 2";

fn lease(name: &str, is_mac_os: bool) -> Lease {
    let runtime = if is_mac_os { RuntimeId::Tart } else { RuntimeId::Docker };
    Lease {
        name: format!("{TASK_INSTANCE_PREFIX}{name}"),
        runtime,
        is_mac_os,
        // Before anything that the fleet asks for.
        since: Timestamp::from_unix_seconds(NOW - 60.0).unwrap(),
    }
}

/// Asks for room for the task `name` on a machine that fits `total`, and leaves a ticket without it.
fn ask(tasks: &InstanceLedger, lease: &Lease, total: usize) -> Option<Blockage> {
    let limits = SlotLimits {
        total,
        is_mac_os: lease.is_mac_os,
        total_only_with_tasks: false,
    };
    tasks.admit(lease, limits, &[], Some(&lease.name)).unwrap()
}

/// The instances of the fleet that the ledger has, by name.
fn of_fleet(ledger: &InstanceLedger) -> Vec<String> {
    let names = ledger.live().unwrap().into_iter().map(|lease| lease.name);
    names.filter(|name| InstanceNaming::default().is_ours(name)).collect()
}

async fn until_idle(world: &World, count: usize) -> Vec<String> {
    world.forge().queue(count);
    world.engine.poll_now();
    world.until_phase(VmPhase::Ready, count).await
}

async fn a_task_takes_room_from_the_fleet(mode: Mode) {
    let world = Setup::new(mode).config(TWO).build();
    let tasks = world.other_ledger();
    assert_eq!(ask(&tasks, &lease("a", false), 2), None);
    world.engine.start().await.unwrap();
    world.forge().queue(2);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(world.names().len(), 1);
    let said = "not starting a runner yet: 2 instances are running or about to and this";
    let says = || {
        let entries = world.log.recent(5_000);
        entries.iter().filter(|entry| entry.message.contains(said)).count()
    };
    assert_eq!(says(), 1, "once, not in every pass");

    // The task ends.
    tasks.release(&lease("a", false).name);
    world.until_phase(VmPhase::Ready, 2).await;
    world.forge().queue(0);
    world.stop_clean().await;
    assert_eq!(of_fleet(&tasks), [""; 0]);
}

async fn a_fleet_that_waits_is_before_a_task_that_comes_later(mode: Mode) {
    let world = Setup::new(mode).config("isolation: shared\nmax_runners: 1").build();
    let tasks = world.other_ledger();
    assert_eq!(ask(&tasks, &lease("a", false), 1), None);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.engine.poll_now();
    let waits = "not starting a runner yet: 1 instance is running or about to and this";
    world.until_so("it waits", |_| world.logged(waits)).await;
    let later = Lease {
        since: Timestamp::from_unix_seconds(NOW + 1e8).unwrap(),
        ..lease("later", false)
    };
    tasks.release(&lease("a", false).name);
    assert!(ask(&tasks, &later, 1).is_some());
    world.until_one(VmPhase::Ready).await;
    tasks.withdraw(&later.name);
    world.stop_clean().await;
}

async fn a_fleet_that_starts_nothing_leaves_the_line(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1\nauto_resume: false")
        .build();
    let tasks = world.other_ledger();
    assert_eq!(ask(&tasks, &lease("a", false), 1), None);
    world.engine.start().await.unwrap();
    let later = Lease {
        since: Timestamp::from_unix_seconds(NOW + 1e8).unwrap(),
        ..lease("later", false)
    };
    // The task gets its room only when no ticket of the fleet is before it.
    let gets_room = || {
        let is_admitted = ask(&tasks, &later, 2).is_none();
        tasks.release(&later.name);
        tasks.withdraw(&later.name);
        is_admitted
    };
    for ends_run in [false, true] {
        world.forge().queue(1);
        world.engine.poll_now();
        world.until_so("a place in the line", |_| !gets_room()).await;
        if ends_run {
            world.engine.detach().await;
            assert!(gets_room());
        } else {
            world.engine.pause();
            world.engine.poll_now();
            world.until_so("no place", |_| gets_room()).await;
            world.engine.resume();
        }
    }
}

async fn the_instances_of_the_fleet_count_for_tasks(mode: Mode) {
    let world = Setup::new(mode).config(TWO).start().await;
    let names = until_idle(&world, 2).await;
    for name in &names {
        world.forge().take_job(name);
    }
    world.until_phase(VmPhase::Busy, 2).await;
    let tasks = world.other_ledger();
    let mut sorted = names.clone();
    sorted.sort();
    assert_eq!(of_fleet(&tasks), sorted);
    let task = lease("a", false);
    let full = Blockage::Total { running: 2, limit: 2 };
    assert_eq!(ask(&tasks, &task, 2), Some(full));
    world.forge().finish_job(&names[0], true);
    world.until_so("room", |_| ask(&tasks, &task, 2).is_none()).await;
    world.stop_clean().await;
}

async fn tasks_in_macos_vms_keep_the_fleet_from_a_third(mode: Mode) {
    let world = Setup::new(mode)
        .tart("runtimes: {default: tart}\nimage: base")
        .config("isolation: shared\nmax_runners: 4")
        .build();
    let tasks = world.other_ledger();
    assert_eq!(ask(&tasks, &lease("a", true), 4), None);
    world.engine.start().await.unwrap();
    world.forge().queue(2);
    let name = world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(world.names(), [name]);
    assert!(world.logged("2 macOS VMs are running or about to and macOS allows 2"));
    world.stop_clean().await;
}

async fn a_runner_on_the_machine_itself_takes_no_room(mode: Mode) {
    let routed = "isolation: shared\nmax_runners: 1\nruntimes: {routes: [{pattern: acme/api@Deploy, runtime: host, \
                  isolation: none, consent: true}]}";
    let world = Setup::new(mode).config(routed).build();
    let tasks = world.other_ledger();
    assert_eq!(ask(&tasks, &lease("a", false), 1), None);
    world.engine.start().await.unwrap();
    world.forge().queue_named(&["Deploy / production"]);
    world.engine.poll_now();
    world.until_one(VmPhase::Ready).await;
    assert_eq!(world.on_host().await.len(), 1);
    assert_eq!(of_fleet(&tasks), [""; 0]);
    world.stop_clean().await;
}

async fn an_idle_instance_goes_for_a_task_that_waits(mode: Mode) {
    let floor = "isolation: shared\nmax_runners: 2\nmin_runners: 2";
    let world = Setup::new(mode).config(floor).start().await;
    world.until_phase(VmPhase::Ready, 2).await;
    let tasks = world.other_ledger();
    let task = lease("a", false);
    assert!(ask(&tasks, &task, 2).is_some());
    world.until_so("room", |_| ask(&tasks, &task, 2).is_none()).await;
    assert!(world.logged("deleting instance (a task waits for its room)"));
    // What `min_runners` wants back waits behind the task.
    world.passes(3).await;
    assert_eq!(world.names().len(), 1);
    assert_eq!(
        world.docker().control().count(RuntimeOperation::Teardown),
        1,
        "one, not both"
    );
    tasks.release(&task.name);
    world.until_phase(VmPhase::Ready, 2).await;
    world.stop_clean().await;
}

async fn a_busy_instance_ends_its_job_first(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1")
        .start()
        .await;
    let name = world.until_busy().await;
    let tasks = world.other_ledger();
    let task = lease("a", false);
    assert!(ask(&tasks, &task, 1).is_some());
    world.passes(3).await;
    assert_eq!(world.names(), [name]);
    world.stop_clean().await;
}

/// The record says idle, and the forge knows better.
async fn a_runner_that_just_got_a_job_stays_and_the_next_one_goes(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 2\nmin_runners: 2")
        .start()
        .await;
    world.until_phase(VmPhase::Ready, 2).await;
    let before = world.names();
    world.forge().can.refuse_removal.store(true, Ordering::SeqCst);
    let refused = || FakeError::new("it has a job").into();
    let control = world.forge().control();
    control.fail_next(ForgeOperation::DeleteRunner, refused);
    let tasks = world.other_ledger();
    let task = lease("a", false);
    assert!(ask(&tasks, &task, 2).is_some());
    world.until_so("room", |_| ask(&tasks, &task, 2).is_none()).await;
    let left = world.names();
    assert_eq!(left.len(), 1);
    let kept = format!("[{}] keeping: Gitea did not remove its runner (it has a job)", left[0]);
    let entries = world.log.recent(5_000);
    let mut lines = entries
        .iter()
        .map(|entry| format!("[{}] {}", entry.component, entry.message));
    assert!(lines.any(|line| line == kept));
    assert!(before.contains(&left[0]));
    tasks.release(&task.name);
    world.stop_clean().await;
}

async fn a_warm_vm_goes_before_an_idle_runner(mode: Mode) {
    let world = Setup::new(mode)
        .tart("runtimes: {default: tart}\nimage: base\nwarm_pool: 1")
        .config("isolation: shared\nmax_runners: 3\nmin_runners: 1")
        .start()
        .await;
    let is_so = |phase| move |record: &kinhin_domain::VmRecord| record.phase == phase;
    world
        .until_so("both", |status| {
            status.records.iter().any(is_so(VmPhase::Warm)) && status.records.iter().any(is_so(VmPhase::Ready))
        })
        .await;
    let ready = world
        .engine
        .status()
        .records
        .into_iter()
        .find(is_so(VmPhase::Ready))
        .unwrap();
    let tasks = world.other_ledger();
    let task = lease("a", true);
    assert!(ask(&tasks, &task, 4).is_some());
    world.until_so("room", |_| ask(&tasks, &task, 4).is_none()).await;
    world.passes(3).await;
    assert_eq!(world.names(), [ready.id], "and no warm one in its place");
    tasks.release(&task.name);
    world.stop_clean().await;
}

async fn a_linux_vm_does_not_help_a_task_that_needs_macos(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmin_runners: 1")
        .start()
        .await;
    let name = world.until_one(VmPhase::Ready).await;
    let tasks = world.other_ledger();
    for running in ["a", "b"] {
        assert_eq!(ask(&tasks, &lease(running, true), 9), None);
    }
    assert_eq!(ask(&tasks, &lease("c", true), 9), Some(Blockage::MacOs { running: 2 }));
    world.passes(3).await;
    assert_eq!(world.names(), [name]);
    world.stop_clean().await;
}

async fn a_ledger_that_cannot_be_written_starts_nothing(mode: Mode) {
    let world = Setup::new(mode).config(TWO).build();
    let folder = world.folder.path().join("instances");
    // No folder can be made there.
    std::fs::write(&folder, "").unwrap();
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.engine.poll_now();
    let says = "not starting a runner yet: the instance ledger cannot be used";
    world.until_so("a refusal", |_| world.logged(says)).await;
    assert_eq!(world.names(), [""; 0]);
    std::fs::remove_file(&folder).unwrap();
    world.until_one(VmPhase::Ready).await;
    world.stop_clean().await;
}

async fn the_next_engine_goes_on_with_the_ledger(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1")
        .start()
        .await;
    let name = world.until_busy().await;
    world.engine.detach().await;
    let tasks = world.other_ledger();
    assert_eq!(
        of_fleet(&tasks),
        std::slice::from_ref(&name),
        "also between two engines"
    );
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.until_one(VmPhase::Busy).await;
    world.passes(2).await;
    assert_eq!(of_fleet(&tasks), [name]);
    world.stop_clean().await;
    assert_eq!(of_fleet(&tasks), [""; 0]);
}

async fn what_a_dead_engine_left_is_dropped(mode: Mode) {
    let world = Setup::new(mode).config(TWO).build();
    let dead = world.other_ledger();
    let left = Lease {
        name: OLD.to_owned(),
        ..lease("", false)
    };
    dead.hold(&left).unwrap();
    drop(dead);
    let tasks = world.other_ledger();
    assert_eq!(tasks.recorded().unwrap(), [left]);
    world.engine.start().await.unwrap();
    world
        .until_so("no record", |_| tasks.recorded().unwrap().is_empty())
        .await;
    world.stop_clean().await;
}
