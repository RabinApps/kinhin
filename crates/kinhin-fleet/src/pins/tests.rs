//! `QueuePinTests`, without what only Tart has.

use kinhin_domain::RuntimeId;

use super::*;

/// Jobs that wait, the oldest first.
fn jobs(ids: &[&str]) -> Vec<QueuedJob> {
    let job = |(position, id): (usize, &&str)| QueuedJob {
        id: (*id).to_owned(),
        name: format!("the job {id}"),
        repo: None,
        account: "main".to_owned(),
        enqueued_at: None,
        position,
        pool: RuntimeId::Docker,
        image: None,
        unservable: None,
        resources: None,
        pinned: false,
    };
    (1..).zip(ids).map(job).collect()
}

fn pins(ids: &[&str]) -> Pins {
    Pins(ids.iter().map(|id| (*id).to_owned()).collect())
}

/// `testPinAcceptsAnUnambiguousPrefixAndRejectsAmbiguousOrUnknown`, `testAnEmptyIDNeverPinsTheOnlyQueuedJob`,
/// `testPinsAreOrderedAndANewPinGoesLast`, `testPinningAtAnIndexPlacesAndMovesAJob`
#[test]
fn a_pin_names_one_job_and_takes_its_place() {
    let waiting = jobs(&["a#7", "a#77", "b/x", "c"]);
    for (before, id, index, after) in [
        (vec![], "a#7", None, Some(vec!["a#7"])),
        (vec![], "b", None, Some(vec!["b/x"])),
        (vec![], "a#", None, None),
        (vec![], "", None, None),
        (vec![], "d", None, None),
        (vec!["c"], "b/x", None, Some(vec!["c", "b/x"])),
        (vec!["c"], "b/x", Some(0), Some(vec!["b/x", "c"])),
        (vec!["c", "b/x", "a#7"], "c", Some(2), Some(vec!["b/x", "a#7", "c"])),
        (vec!["c", "b/x", "a#7"], "b/x", Some(99), Some(vec!["c", "a#7", "b/x"])),
        (vec!["c", "b/x"], "c", None, Some(vec!["b/x", "c"])),
    ] {
        let mut changed = pins(&before);
        let job = changed.add(id, index, &waiting);
        assert_eq!(job.is_some(), after.is_some(), "{before:?} {id} {index:?}");
        assert_eq!(changed.0, after.unwrap_or(before), "{id} {index:?}");
    }
    let one = jobs(&["only"]);
    assert_eq!(pins(&[]).add("", None, &one), None);
    assert_eq!(pins(&[]).add("on", None, &one).as_ref(), one.first());
}

/// `testClearingAnExactIDLeavesAPinThatOnlySharesItsPrefix`,
/// `testClearingAnUnpinnedQueuedJobNeverClearsAPinThatSharesItsPrefix`,
/// `testClearingByAUniquePrefixNoMatchAndBadIDs`, `testUnpinningKeepsTheOthersInOrder`
#[test]
fn clearing_a_pin_takes_no_other() {
    for (before, waiting, id, after) in [
        (vec!["a#7", "a#77", "a#9"], vec![], "a#7", Some(vec!["a#77", "a#9"])),
        (vec!["a#7", "a#77", "a#9"], vec![], "a#77", Some(vec!["a#7", "a#9"])),
        (vec!["a#77"], vec!["a#7", "a#77"], "a#7", Some(vec!["a#77"])),
        (vec!["a#77"], vec!["a#77"], "a#7", Some(vec![])),
        (vec!["a#7", "b#9"], vec![], "b", Some(vec!["a#7"])),
        (vec!["a#7"], vec![], "nope", Some(vec!["a#7"])),
        (vec!["a#7", "a#9"], vec![], "a#", None),
        (vec!["a#7"], vec![], "", None),
    ] {
        let mut changed = pins(&before);
        assert_eq!(changed.remove(id, &jobs(&waiting)), after.is_some(), "{before:?} {id}");
        assert_eq!(changed.0, after.unwrap_or(before), "{id}");
    }
}

/// `testClearingAPinRestoresFirstInFirstOutOrder`
#[test]
fn pinned_jobs_are_listed_first_in_the_order_of_the_pins() {
    let shown = |jobs: &[QueuedJob]| {
        let entry = |job: &QueuedJob| (job.position, job.pinned);
        jobs.iter().map(entry).collect::<Vec<_>>()
    };
    let listed = pins(&["c", "b", "gone"]).arrange(jobs(&["a", "b", "c", "d"]));
    assert_eq!(shown(&listed), [(3, true), (2, true), (1, false), (4, false)]);
    let listed = pins(&[]).arrange(listed);
    assert_eq!(shown(&listed), [(1, false), (2, false), (3, false), (4, false)]);
}

#[test]
fn the_pin_of_a_job_that_left_is_forgotten() {
    let mut pins = pins(&["c", "gone", "a"]);
    pins.keep_only(&jobs(&["a", "b", "c"]));
    assert_eq!(pins.0, ["c", "a"]);
}

#[test]
fn a_pin_of_one_of_equal_jobs_counts_for_their_key() {
    for (pin, has) in [("a#7", true), ("a#7~2", true), ("a#77", false), ("a", false)] {
        assert_eq!(pins(&["c", pin]).has("a#7"), has, "{pin}");
    }
}
