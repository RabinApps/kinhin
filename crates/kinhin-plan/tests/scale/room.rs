//! `PlacementTests` for `PlacementRoom`.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId::{AppleContainer, Docker, Tart};
use kinhin_domain::VmPhase;
use kinhin_plan::scale::{Borrow, Budget, IdleKey, Input, MacosVms, Room};

use crate::support::{fleet, jobs, names, pool, record};

fn claims(input: &Input, keys: &[&IdleKey]) -> Vec<bool> {
    let keys: Vec<_> = keys.iter().map(|key| (*key).clone()).collect();
    let mut room = Room::new(input);
    keys.iter().map(|key| room.claim(key)).collect()
}

/// testRoomIsTakenInTurnUpToTheFleetCap
#[test]
fn room_is_taken_in_turn_up_to_the_fleet_cap() {
    let mut input = fleet(2, &[Tart, AppleContainer], &[]);
    input.runtime_caps = jobs([(AppleContainer, 1)]);
    let (container, vm) = (IdleKey::runtime(AppleContainer), IdleKey::image(""));
    assert_eq!(
        claims(&input, &[&container, &container, &vm, &vm]),
        [true, false, true, false]
    );
    input.runners_per_vm = 2;
    assert_eq!(
        claims(&input, &[&container, &container, &container]),
        [true, true, false]
    );
    input.held_runtimes = BTreeSet::from([AppleContainer]);
    assert_eq!(claims(&input, &[&container, &vm]), [false, true]);
}

/// testAnIdleRunnerIsClaimedBeforeANewInstance, testAStaleWarmVMIsNoFreeSlot
#[test]
fn an_idle_runner_is_claimed_before_a_new_instance() {
    let vm = IdleKey::image("");
    for (phase, max, warm, expected) in [
        (VmPhase::Ready, 1, 0, [true, false]),
        (VmPhase::Busy, 1, 0, [false, false]),
        (VmPhase::Busy, 2, 0, [true, false]),
        // The pass deletes a warm VM that no `warm_pool` wants.
        (VmPhase::Warm, 0, 0, [false, false]),
        (VmPhase::Warm, 1, 0, [true, false]),
        (VmPhase::Warm, 1, 1, [true, false]),
        (VmPhase::Warm, 0, 1, [true, false]),
        (VmPhase::Failed, 1, 0, [true, false]),
    ] {
        let mut input = fleet(max, &[Tart], &[]);
        input.records = vec![record("one", phase, None, Tart)];
        input.warm.targets = [(String::new(), warm)].into();
        assert_eq!(claims(&input, &[&vm, &vm]), expected, "{phase:?} {max} {warm}");
    }
}

#[test]
fn the_pools_and_the_vms_keep_to_their_own_limits() {
    let mut input = fleet(9, &[Tart, AppleContainer], &[]);
    input.containers.pools = [
        ("big".to_owned(), pool(4, 8, None)),
        ("one".to_owned(), pool(1, 1, Some(1))),
    ]
    .into();
    "one".clone_into(&mut input.containers.default_pool);
    input.containers.budget = Some(Budget::new(6, 12));
    let (big, one) = (IdleKey::container_pool("big"), IdleKey::container_pool("one"));
    assert_eq!(claims(&input, &[&big, &big, &one, &one]), [true, false, true, false]);
    input.macos_vms = Some(MacosVms {
        most: 1,
        linux_images: names(&["linux"]),
    });
    let (mac, linux) = (IdleKey::image("xcode"), IdleKey::image("linux"));
    assert_eq!(claims(&input, &[&mac, &mac, &linux, &linux]), [true, false, true, true]);
}

#[test]
fn a_pool_without_room_could_never_start_anything() {
    let mut input = fleet(0, &[Tart, AppleContainer, Docker], &[]);
    input.runtime_caps = jobs([(Tart, 2), (Docker, 0)]);
    input.shapes = [(Tart, Budget::new(4, 8)), (Docker, Budget::new(2, 4))].into();
    input.containers.pools = [
        ("big".to_owned(), pool(4, 8, Some(1))),
        ("small".to_owned(), pool(2, 4, None)),
    ]
    .into();
    input.containers.budget = Some(Budget::new(2, 4));
    // What holds an instance back for a while is not meant.
    input.records = vec![record("one", VmPhase::Busy, None, AppleContainer)];
    input.held_runtimes = BTreeSet::from([Tart, AppleContainer]);
    input.containers.unavailable = names(&["small"]);
    let keys = [
        IdleKey::image("xcode"),
        IdleKey::runtime(Docker),
        IdleKey::container_pool("big"),
        IdleKey::container_pool("small"),
    ];
    let can_start = |input: &Input| keys.each_ref().map(|key| input.can_ever_start(key));
    assert_eq!(can_start(&input), [true, false, false, true]);
    // Whoever may borrow has the whole host.
    let shapes = [
        (Tart, Budget::new(4, 8)),
        (Docker, Budget::new(2, 4)),
        (AppleContainer, Budget::new(2, 4)),
    ];
    input.borrow = Some(Borrow {
        usable: Budget::new(4, 8),
        shapes: shapes.into(),
        docker_max_slots: Some(8),
    });
    assert_eq!(can_start(&input), [true, true, true, true]);
}
