//! The parts of `PlacementTests` that need no config.

use super::*;

fn target(key: IdleKey, os: GuestOs, cpus: i64, memory_gb: i64, labels: &[&str]) -> Target {
    Target {
        key,
        os,
        cpus,
        memory_gb,
        disk_gb: None,
        labels: owned(labels),
    }
}

fn owned(labels: &[&str]) -> Vec<String> {
    labels.iter().map(|label| (*label).to_owned()).collect()
}

/// Two container pools, Docker, a Linux VM and a macOS VM.
fn targets() -> Vec<Target> {
    use GuestOs::{Linux, MacOs};
    vec![
        target(IdleKey::image(""), MacOs, 4, 8, &["self-hosted", "macOS"]),
        target(IdleKey::image("linux"), Linux, 4, 8, &["self-hosted", "vm"]),
        target(
            IdleKey::runtime(RuntimeId::Docker),
            Linux,
            2,
            4,
            &["self-hosted", "x64"],
        ),
        target(IdleKey::container_pool("big"), Linux, 8, 16, &["self-hosted", "big"]),
        target(IdleKey::container_pool("small"), Linux, 2, 4, &["self-hosted", "small"]),
    ]
}

fn sizes() -> Sizes {
    let large = Size {
        cpus: 8,
        memory_gb: 16,
        disk_gb: None,
    };
    let roomy = Size {
        disk_gb: Some(80),
        ..Size::default()
    };
    Sizes::from([("large".to_owned(), large), ("roomy".to_owned(), roomy)])
}

/// Where a job that asks for `asked` goes, when only the targets in `room` have some.
fn place(asked: &[&str], room: &[&str]) -> String {
    let (targets, sizes) = (targets(), sizes());
    let placement = Placement::new(&targets, &sizes);
    let asked = owned(asked);
    let placed = placement.place(&asked, |_| true, |target| room.contains(&&*target.key.to_string()));
    assert_eq!(placement.is_general(&asked), placed != Placed::AsLabeled, "{asked:?}");
    match placed {
        Placed::AsLabeled => "as labeled".to_owned(),
        Placed::On(target) => target.key.to_string(),
        Placed::Nowhere => "nowhere".to_owned(),
    }
}

/// testTheGeneralNamePrefersTheSmallestContainer, testAFullTargetSpillsToTheNextOne,
/// testALargeJobNeverTakesASmallerTarget, testAJobsOtherLabelsMustBeOnTheTarget, testAJobNamingNoGeneralNameIsUntouched
#[test]
fn a_general_job_goes_to_the_smallest_target_with_room() {
    let (small, big) = ("appleContainer/small", "appleContainer/big");
    let all = [small, big, "docker", "tart/linux", "tart"];
    for (asked, room, expected) in [
        (&["kinhin"][..], &all[..], small),
        (&["kinhin"], &all[1..], big),
        (&["kinhin"], &all[2..], "docker"),
        (&["kinhin"], &all[3..], "tart/linux"),
        (&["kinhin"], &all[4..], "tart"),
        // Full: it waits for the first.
        (&["kinhin"], &[], small),
        (&["kinhin-linux"], &["tart"], small),
        (&["Kinhin-Large"], &all, big),
        (&["kinhin-linux-large"], &[small], big),
        (&["Self-Hosted", "kinhin-macos"], &all, "tart"),
        (&["kinhin", "MACOS"], &all, "tart"),
        (&["kinhin", "x64"], &all, "docker"),
        (&["kinhin", "gpu"], &all, "nowhere"),
        (&["kinhin-macos-large"], &all, "nowhere"),
        (&["kinhin-linux", "kinhin-macos"], &all, "nowhere"),
        (&["self-hosted", "kinhin-container-big"], &all, "as labeled"),
        (&[], &all, "as labeled"),
    ] {
        assert_eq!(place(asked, room), expected, "{asked:?} {room:?}");
    }
}

/// testARunnerRegistersOnlyTheSizesItsShapeMeets, and the disk of testANamedImagesListedDiskDecidesItsSizes
#[test]
fn a_target_has_the_names_of_the_sizes_it_meets() {
    let sizes = sizes();
    let targets = targets();
    let (mac, big, small) = (&targets[0], &targets[3], &targets[4]);
    assert_eq!(small.names(&sizes), ["kinhin", "kinhin-linux"]);
    assert_eq!(
        big.names(&sizes),
        ["kinhin", "kinhin-linux", "kinhin-large", "kinhin-linux-large"]
    );
    for (disk_gb, has_disk) in [(None, false), (Some(79), false), (Some(80), true)] {
        let mac = Target { disk_gb, ..mac.clone() };
        let names = mac.names(&sizes);
        assert_eq!(names.contains(&"kinhin-macos-roomy".to_owned()), has_disk, "{names:?}");
        assert!(!names.contains(&"kinhin-large".to_owned()), "{names:?}");
    }
    let tall = Size {
        cpus: 1,
        memory_gb: 5,
        disk_gb: None,
    };
    assert!(!small.meets(&tall) && mac.meets(&tall));
}

#[test]
fn every_name_is_known_whether_a_target_has_it_or_not() {
    let sizes = Sizes::from([("large".to_owned(), Size::default())]);
    let names: Vec<_> = all_names(&sizes).into_iter().collect();
    let expected = [
        "kinhin",
        "kinhin-large",
        "kinhin-linux",
        "kinhin-linux-large",
        "kinhin-macos",
        "kinhin-macos-large",
    ];
    assert_eq!(names, expected);
}

/// Swift: `JobResourcesEngineTests`, a job that asks for a size goes to a target that can ever give it.
#[test]
fn a_job_with_a_size_goes_where_that_can_be_had() {
    let (targets, sizes) = (targets(), sizes());
    let placement = Placement::new(&targets, &sizes);
    let asked = owned(&["kinhin-linux"]);
    // Where nobody can give it, the queue of the first target says why it does not run.
    for (able, expected) in [("docker", "docker"), ("none", "appleContainer/small")] {
        let place = placement.place(&asked, |target| target.key.to_string() == able, |_| true);
        assert!(
            matches!(place, Placed::On(target) if target.key.to_string() == expected),
            "{able}: {place:?}"
        );
    }
}
