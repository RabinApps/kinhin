use std::sync::atomic::{AtomicUsize, Ordering};
use std::thread;

use kinhin_domain::HostOs;

use super::*;

fn occupant(name: &str, is_mac_os: bool) -> Occupant {
    Occupant {
        name: name.to_owned(),
        is_mac_os,
    }
}

// testWaitersAreServedFirstComeFirstServed
#[test]
fn waiters_are_served_first_come_first_served() {
    let bench = Bench::new();
    let [a, b, early, late] = [(); 4].map(|()| bench.ledger());
    assert_eq!(admit(&a, "a", MAC_OS, 0), None);
    assert_eq!(admit(&b, "b", MAC_OS, 0), None);
    assert_eq!(admit(&early, "early", MAC_OS, 1), Some(Blockage::MacOs { running: 2 }));
    assert!(admit(&late, "late", MAC_OS, 2).is_some());

    a.release("kinhintask-a");
    assert!(admit(&late, "late", MAC_OS, 2).is_some(), "the earlier waiter's turn");
    assert_eq!(admit(&early, "early", MAC_OS, 1), None);
    assert!(!bench.ticket("kinhintask-early").exists());

    b.release("kinhintask-b");
    assert_eq!(admit(&late, "late", MAC_OS, 2), None);
}

#[test]
fn asking_again_later_keeps_the_place_in_line() {
    let bench = Bench::new();
    let [holder, early, late] = [(); 3].map(|()| bench.ledger());
    let one = SlotLimits { total: 1, ..LINUX };
    assert_eq!(admit(&holder, "holder", one, 0), None);
    assert!(admit(&early, "early", one, 1).is_some());
    assert!(admit(&late, "late", one, 2).is_some());

    // The time in the ticket counts, not the one it asks with now.
    assert!(admit(&early, "early", one, 9).is_some());
    holder.release("kinhintask-holder");

    assert!(admit(&late, "late", one, 2).is_some());
    assert_eq!(admit(&early, "early", one, 9), None);
}

// testALinuxInstancePassesAMacOSWaiterTheMacOSLimitHoldsBack
#[test]
fn a_linux_instance_passes_a_waiter_that_apples_limit_holds_back() {
    let bench = Bench::new();
    let [a, b, waiter, linux] = [(); 4].map(|()| bench.ledger());
    assert_eq!(admit(&a, "a", MAC_OS, 0), None);
    assert_eq!(admit(&b, "b", MAC_OS, 0), None);
    assert!(admit(&waiter, "waiter", MAC_OS, 1).is_some());

    assert_eq!(admit(&linux, "linux", LINUX, 2), None);
}

// testALaterCallerLeavesRoomWithinAnEarlierWaitersLimit
#[test]
fn a_later_caller_leaves_room_within_an_earlier_waiters_limit() {
    let bench = Bench::new();
    let [a, b, small, big] = [(); 4].map(|()| bench.ledger());
    let two = SlotLimits { total: 2, ..LINUX };
    let eight = SlotLimits { total: 8, ..LINUX };
    assert_eq!(admit(&a, "a", LINUX, 0), None);
    assert_eq!(admit(&b, "b", LINUX, 0), None);
    assert_eq!(
        admit(&small, "small", two, 1),
        Some(Blockage::Total { running: 2, limit: 2 })
    );

    // A higher limit must not let later callers keep the host too full for the earlier one.
    assert!(admit(&big, "big", eight, 2).is_some());
    a.release("kinhintask-a");
    assert!(admit(&big, "big", eight, 2).is_some());
    assert_eq!(admit(&small, "small", two, 1), None);
}

// testAWaiterThatEndedOrGaveUpHoldsNothingBack
#[test]
fn a_waiter_that_ended_or_gave_up_holds_nothing_back() {
    let bench = Bench::new();
    let [a, b, gone, quitter] = [(); 4].map(|()| bench.ledger());
    assert_eq!(admit(&a, "a", MAC_OS, 0), None);
    assert_eq!(admit(&b, "b", MAC_OS, 0), None);
    assert!(admit(&gone, "gone", MAC_OS, 1).is_some());
    assert!(admit(&quitter, "quitter", MAC_OS, 2).is_some());

    // The end of a process closes its files.
    drop(gone);
    b.withdraw("kinhintask-quitter");
    assert!(bench.ticket("kinhintask-quitter").exists(), "not its own");
    quitter.withdraw("kinhintask-quitter");
    assert!(!bench.ticket("kinhintask-quitter").exists());
    drop((a, b));

    assert_eq!(admit(&bench.ledger(), "c", MAC_OS, 3), None);
    assert!(!bench.ticket("kinhintask-gone").exists());
    assert_eq!(bench.logged(), [""; 0]);
}

// testConcurrentCallersNeverExceedTheLimit
#[test]
fn callers_at_the_same_time_never_exceed_the_limit() {
    let bench = Bench::new();
    let (now, most) = (AtomicUsize::new(0), AtomicUsize::new(0));
    thread::scope(|scope| {
        for index in 0..12 {
            let (ledger, now, most) = (bench.ledger(), &now, &most);
            scope.spawn(move || {
                let name = index.to_string();
                while admit(&ledger, &name, MAC_OS, index).is_some() {
                    thread::yield_now();
                }
                most.fetch_max(now.fetch_add(1, Ordering::SeqCst) + 1, Ordering::SeqCst);
                thread::yield_now();
                now.fetch_sub(1, Ordering::SeqCst);
                ledger.release(&format!("kinhintask-{name}"));
            });
        }
    });

    assert!((1..=MAC_OS_VM_LIMIT).contains(&most.into_inner()));
    assert_eq!(bench.ledger().live().unwrap(), []);
    assert_eq!(bench.logged(), [""; 0]);
}

// testRunningVMsThatAreNotKinhinsCountTowardTheMacOSLimit
#[test]
fn what_the_runtime_lists_counts_and_a_lease_knows_better() {
    let bench = Bench::new();
    let ledger = bench.ledger();
    let mine = [occupant("mine-1", true), occupant("mine-2", true)];
    let ask = |listed: &[Occupant]| ledger.admit(&lease("kinhintask-a"), MAC_OS, listed, None).unwrap();

    assert_eq!(ask(&mine), Some(Blockage::MacOs { running: 2 }));
    assert_eq!(fs::read_dir(bench.directory().join("waiting")).unwrap().count(), 0);

    // The instance that is asked for does not stand in its own way.
    assert_eq!(ask(&[occupant("kinhintask-a", true), occupant("mine-1", true)]), None);
    assert_eq!(names(&ledger.live().unwrap()), ["kinhintask-a"]);

    // The guest is not known yet, and the record says that it runs Linux.
    let linux = bench.ledger();
    assert_eq!(admit(&linux, "linux", LINUX, 0), None);
    let listed = [occupant("kinhintask-linux", true)];
    assert_eq!(
        bench.ledger().admit(&lease("kinhin-1"), MAC_OS, &listed, None).unwrap(),
        None
    );
}

// testTasksCountAgainstTheFleetsCapacity
#[test]
fn the_total_counts_for_the_fleet_only_while_there_are_tasks() {
    let fleet_limits = SlotLimits {
        total: 1,
        total_only_with_tasks: true,
        ..LINUX
    };
    let full = Some(Blockage::Total { running: 1, limit: 1 });
    let ask = |fleet: &InstanceLedger, name: &str| {
        let lease = Lease {
            is_mac_os: false,
            since: at(5),
            ..lease(name)
        };
        fleet.admit(&lease, fleet_limits, &[], Some("fleet-0")).unwrap()
    };

    let alone = Bench::new();
    let fleet = alone.ledger();
    assert_eq!(ask(&fleet, "kinhin-1"), None);
    assert_eq!(ask(&fleet, "kinhin-2"), None, "the fleet's plan keeps its own total");

    let holding = Bench::new();
    let (fleet, task) = (holding.ledger(), holding.ledger());
    assert_eq!(admit(&task, "a", LINUX, 0), None);
    assert_eq!(ask(&fleet, "kinhin-1"), full);

    let waiting = Bench::new();
    let (fleet, task) = (waiting.ledger(), waiting.ledger());
    assert!(admit(&task, "a", SlotLimits { total: 0, ..LINUX }, 0).is_some());
    assert_eq!(ask(&fleet, "kinhin-1"), Some(Blockage::Total { running: 1, limit: 0 }));
}

// testTasksHoldingBothMacOSSlotsKeepTheFleetFromStartingAVM
#[test]
fn the_fleets_tickets_hold_tasks_back_but_not_the_fleet() {
    let bench = Bench::new();
    let [a, b, fleet, task] = [(); 4].map(|()| bench.ledger());
    let fleet_limits = SlotLimits {
        total_only_with_tasks: true,
        ..MAC_OS
    };
    assert_eq!(admit(&a, "a", MAC_OS, 0), None);
    assert_eq!(admit(&b, "b", MAC_OS, 0), None);
    let ask = |name: &str, ticket: &str, second: u32| {
        let lease = Lease {
            since: at(second),
            ..lease(name)
        };
        fleet.admit(&lease, fleet_limits, &[], Some(ticket)).unwrap()
    };
    assert!(ask("kinhin-1", "fleet-0", 1).is_some());
    assert!(ask("kinhin-2", "fleet-1", 2).is_some());

    a.release("kinhintask-a");
    assert!(admit(&task, "later", MAC_OS, 3).is_some(), "the fleet was first");
    assert_eq!(ask("kinhin-2", "fleet-1", 2), None, "it orders its own itself");
}

#[test]
fn the_fleet_gives_up_its_own_tickets_from_a_number_on() {
    let bench = Bench::new();
    let (fleet, task) = (bench.ledger(), bench.ledger());
    let full = SlotLimits { total: 0, ..LINUX };
    let queue = |ledger: &InstanceLedger, ticket: &str| {
        assert!(
            ledger
                .admit(&lease("kinhin-1"), full, &[], Some(ticket))
                .unwrap()
                .is_some()
        );
    };
    let tickets = ["fleet-0", "fleet-1", "fleet-10", "fleet-x", "kinhintask-mine"];
    for ticket in tickets {
        queue(&fleet, ticket);
    }
    queue(&task, "fleet-7");
    let left = || {
        let entries = fs::read_dir(bench.directory().join("waiting")).unwrap();
        let mut names: Vec<_> = entries
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .filter_map(|name| name.strip_suffix(".json").map(str::to_owned))
            .collect();
        names.sort();
        names
    };

    fleet.withdraw_fleet_tickets(1);
    assert_eq!(left(), ["fleet-0", "fleet-7", "kinhintask-mine"]);
    fleet.withdraw_fleet_tickets(0);
    assert_eq!(left(), ["fleet-7", "kinhintask-mine"]);
}

#[test]
fn the_task_that_waits_the_longest_is_found_with_what_blocks_it() {
    let bench = Bench::new();
    let [holder, fleet, early, late] = [(); 4].map(|()| bench.ledger());
    let looker = bench.ledger();
    let one = SlotLimits { total: 1, ..LINUX };
    assert_eq!(admit(&holder, "holder", one, 0), None);
    fleet.admit(&lease("kinhin-1"), one, &[], Some("fleet-0")).unwrap();
    assert_eq!(looker.first_waiting_task(&[]).unwrap(), None);
    assert!(admit(&late, "late", one, 2).is_some());
    assert!(admit(&early, "early", one, 1).is_some());
    let look = |listed: &[Occupant]| {
        let (ticket, blockage) = looker.first_waiting_task(listed).unwrap().unwrap();
        (ticket.name, blockage)
    };

    let name = "kinhintask-early".to_owned();
    let blocked = |running| Some(Blockage::Total { running, limit: 1 });
    assert_eq!(look(&[]), (name.clone(), blocked(1)));
    assert_eq!(look(&[occupant("mine", true)]), (name.clone(), blocked(2)));
    holder.release("kinhintask-holder");
    assert_eq!(look(&[]), (name, None));
}

// TaskInstanceSlots.explanation(of:)
#[test]
fn a_blockage_explains_itself() {
    for (blockage, host, expected) in [
        (
            Blockage::MacOs { running: 2 },
            HostOs::MacOs,
            "2 macOS VMs are running or about to and macOS allows 2",
        ),
        (
            Blockage::Total { running: 4, limit: 3 },
            HostOs::MacOs,
            "4 instances are running or about to and this Mac fits 3",
        ),
        (
            Blockage::Total { running: 1, limit: 1 },
            HostOs::Linux,
            "1 instances are running or about to and this Linux host fits 1",
        ),
    ] {
        assert_eq!(blockage.explanation(host), expected);
    }
}
