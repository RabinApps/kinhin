//! macOS runs two VMs of its own kind, whatever images they are from. Swift plans past that, and the starts wait.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId::Tart;
use kinhin_domain::VmPhase::{self, Booting, Busy, Deleting, Ready, Warm};
use kinhin_domain::{RedactedText, Redactor, VmRecord};
use kinhin_plan::scale::{IdleKey, Input, MacosVms, Plan};

use crate::support::{claims, fleet, members, named, names, record};

fn vm(id: &str, phase: VmPhase, image: Option<&str>) -> VmRecord {
    let account = (phase != Warm).then_some("github");
    VmRecord {
        image: image.map(str::to_owned),
        ..record(id, phase, account, Tart)
    }
}

/// Room for six VMs, two of them of macOS; `linux` is the only other image. `queued` are the jobs of each image.
fn input(records: Vec<VmRecord>, queued: &[(&str, i64)]) -> Input {
    let jobs: i64 = queued.iter().map(|(_, count)| count).sum();
    let mut input = fleet(6, &[Tart], &[("github", &[(Tart, jobs)])]);
    input.records = records;
    let images: Vec<_> = queued.iter().filter(|(image, _)| !image.is_empty()).copied().collect();
    input.image_demand = named(&images);
    input.per_account.images = [("github".to_owned(), named(&images))].into();
    input.macos_vms = Some(MacosVms {
        most: 2,
        linux_images: names(&["linux"]),
    });
    input
}

#[test]
fn macos_images_share_two_vms_and_linux_ones_take_the_rest() {
    let busy = |image| vm("busy", Busy, image);
    for (records, queued, expected) in [
        (
            vec![],
            &[("", 2), ("xcode", 2), ("linux", 3)][..],
            &["linux", "linux", "linux", "xcode", "-"][..],
        ),
        (vec![busy(None)], &[("xcode", 3)], &["xcode"]),
        // An image that the config has no more may be of macOS.
        (vec![busy(Some("gone"))], &[("xcode", 3)], &["xcode"]),
        (vec![busy(Some("linux"))], &[("xcode", 3)], &["xcode", "xcode"]),
        // No VM of another image starts instead: it could not take the job.
        (vec![busy(None), vm("other", Busy, Some("xcode"))], &[("xcode", 1)], &[]),
        (
            vec![busy(None), vm("other", Busy, None)],
            &[("", 1), ("linux", 1)],
            &["linux"],
        ),
    ] {
        let plan = Plan::make(&input(records.clone(), queued));
        let (mut found, mut expected) = (members(&plan), expected.to_vec());
        found.sort();
        expected.sort_unstable();
        assert_eq!(found, expected, "{queued:?} {records:?}");
    }
}

#[test]
fn a_pinned_job_waits_when_its_image_has_no_room() {
    let full = vec![vm("one", Busy, None), vm("two", Busy, None)];
    let mut input = input(full, &[("xcode", 1), ("linux", 1)]);
    input.pins.images = vec!["xcode".to_owned()];
    assert_eq!(members(&Plan::make(&input)), ["linux"]);
}

#[test]
fn min_runners_and_floors_keep_to_the_limit() {
    let mut idle = input(vec![vm("one", Busy, None)], &[]);
    idle.bounds.min_runners = 4;
    assert_eq!(members(&Plan::make(&idle)), ["-"]);

    let mut floors = input(vec![vm("one", Busy, None)], &[]);
    floors.min_idle = [IdleKey::image("linux"), IdleKey::image("xcode")]
        .map(|key| (key, 2))
        .into();
    assert_eq!(
        members(&Plan::make(&floors)),
        ["linux idle", "xcode idle", "linux idle"]
    );
}

#[test]
fn warm_vms_of_macos_give_way_to_each_other_only() {
    let warm = |id, image| vm(id, Warm, image);
    let targets = [("", 1), ("linux", 1), ("xcode", 2)];
    let mut fits = input(vec![], &[]);
    fits.warm.targets = named(&targets);
    // The base image comes first, as anywhere.
    assert_eq!(
        Plan::make(&fits).warm_spawn,
        named(&[("", 1), ("linux", 1), ("xcode", 1)])
    );
    fits.records = vec![vm("one", Busy, None), vm("two", Busy, None)];
    assert_eq!(Plan::make(&fits).warm_spawn, named(&[("linux", 1)]));

    let mut taken = input(
        vec![warm("base", None), warm("l", Some("linux")), warm("x", Some("xcode"))],
        &[("xcode", 2)],
    );
    taken.warm.targets = named(&targets);
    let plan = Plan::make(&taken);
    assert_eq!(
        (members(&plan), claims(&plan)),
        (vec!["xcode".to_owned(); 2], vec!["x"])
    );
    assert_eq!(plan.evict, ["base"]);

    // One that is on its way cannot be evicted, so its place is taken.
    let on_its_way = VmRecord {
        pooled: Some(true),
        platform: None,
        ..vm("new", Booting, None)
    };
    let mut held = input(vec![on_its_way], &[("xcode", 2)]);
    held.warm.targets = named(&targets);
    assert_eq!(members(&Plan::make(&held)), ["xcode"]);
}

struct Unchanged;

impl Redactor for Unchanged {
    fn redact(&self, text: &str) -> String {
        text.to_owned()
    }
}

/// The slots that may start now.
fn starting(plan: &Plan) -> usize {
    plan.slots.iter().filter(|slot| !slot.waits).count()
}

#[test]
fn a_vm_that_is_being_removed_has_its_place_until_it_is_gone() {
    let leaving = |id| vm(id, Deleting, None);
    let warm = |id| vm(id, Warm, Some("xcode"));
    let plan = |records: Vec<VmRecord>, queued: &[(&str, i64)]| {
        let mut input = input(records, queued);
        input.warm.targets = named(&[("xcode", 2)]);
        Plan::make(&input)
    };
    // The oldest goes, and the job waits for that.
    let first = plan(vec![warm("old"), warm("new")], &[("", 1)]);
    assert_eq!((members(&first), starting(&first)), (vec!["-".to_owned()], 0));
    assert_eq!(first.evict, ["old"]);
    // The other one need not go too.
    let second = plan(vec![leaving("old"), warm("new")], &[("", 1)]);
    assert_eq!((members(&second), starting(&second)), (vec!["-".to_owned()], 0));
    assert_eq!(second.evict, [""; 0]);
    let third = plan(vec![warm("new")], &[("", 1)]);
    assert_eq!((members(&third), starting(&third)), (vec!["-".to_owned()], 1));
    // A claim takes no room, and a VM of Linux takes none of theirs.
    let claim = plan(vec![leaving("old"), warm("new")], &[("xcode", 1), ("linux", 1)]);
    assert_eq!((claims(&claim), starting(&claim)), (vec!["new"], 2));

    let full = plan(vec![leaving("one"), leaving("two")], &[("", 1)]);
    assert_eq!((members(&full), full.warm_spawn.len()), (vec![], 0));
    // Nobody knows about one whose removal failed.
    let failed = VmRecord {
        error: Some(RedactedText::new("no answer", &Unchanged)),
        ..leaving("one")
    };
    let failed = plan(vec![failed, leaving("two")], &[("", 1)]);
    assert_eq!((members(&failed), starting(&failed)), (vec!["-".to_owned()], 1));
}

#[test]
fn an_account_that_a_warm_vm_is_not_built_for_gets_its_own() {
    let mut input = input(vec![vm("w", Warm, Some("linux"))], &[("linux", 1)]);
    input.warm.targets = named(&[("linux", 1)]);
    assert_eq!(claims(&Plan::make(&input)), ["w"]);
    input.warm.strangers = names(&["github"]);
    let plan = Plan::make(&input);
    assert_eq!((members(&plan), claims(&plan)), (vec!["linux".to_owned()], vec![]));
    // There is room for both.
    assert_eq!(plan.evict, [""; 0]);
}

/// Swift counts the jobs of every image at the density of the base image here, and starts VMs that no job waits for.
#[test]
fn jobs_that_share_a_vm_need_no_vm_of_the_base_image() {
    let mut input = input(vec![], &[("xcode", 3)]);
    input.runners_per_vm = 3;
    input.single_runner.macos_images = Some(BTreeSet::from(["xcode".to_owned()]));
    assert_eq!(members(&Plan::make(&input)), ["xcode"]);
    input.records = vec![vm("one", Ready, Some("xcode"))];
    assert_eq!(members(&Plan::make(&input)), [""; 0]);
}
