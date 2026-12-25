//! Which records and which instances belong together.

use std::collections::BTreeMap;

use kinhin_domain::{InstanceId, InstanceNaming, RuntimeId, VmPhase, VmRecord};

/// What a restart found.
#[derive(Debug, Default, PartialEq)]
pub(super) struct Sorted {
    /// The records that stay, brought up to date, and new ones for the instances that kinhin made and had none of.
    pub(super) kept: Vec<(InstanceId, VmRecord)>,
    /// What was dropped, for the log.
    pub(super) notes: Vec<String>,
}

/// The instances on each runtime that could say which it has.
pub(super) type Listed = BTreeMap<RuntimeId, Vec<InstanceId>>;

/// Sorts `records` by the instances that exist. A runtime that is not in `listed` could not say which it has: that is
/// no proof that one is gone.
/// `unclaimed` makes the record of an instance that has lost its own.
pub(super) fn sort(
    records: Vec<VmRecord>,
    listed: &Listed,
    naming: &InstanceNaming,
    unclaimed: impl Fn(&InstanceId, RuntimeId) -> VmRecord,
) -> Sorted {
    let mut sorted = Sorted::default();
    for record in records {
        let Ok(id) = naming.existing_instance_id(&record.id) else {
            sorted
                .notes
                .push(format!("dropping a record without a valid name: {:?}", record.id));
            continue;
        };
        let runtime = record.runtime_id().unwrap_or_else(|| found_on(&id, listed));
        let is_there = listed.get(&runtime).is_none_or(|listed| listed.contains(&id));
        if is_there {
            sorted.kept.push((id, updated(record, runtime)));
        } else {
            sorted
                .notes
                .push(format!("record for {id} has no matching instance; dropping"));
        }
    }
    let is_unknown = |(_, id): &(RuntimeId, &InstanceId)| {
        naming.is_generated(id.as_str()) && !sorted.kept.iter().any(|(kept, _)| kept == *id)
    };
    let all = listed
        .iter()
        .flat_map(|(runtime, ids)| ids.iter().map(|id| (*runtime, id)));
    let unknown: Vec<_> = all.filter(is_unknown).collect();
    for (runtime, id) in unknown {
        sorted
            .notes
            .push(format!("no record of {id}; asking every forge whether it runs a job"));
        let record = unclaimed(id, runtime);
        sorted.kept.push((id.clone(), record));
    }
    sorted
}

/// Where the instance `id` of a record without a runtime is. Such a record is from a build that had only Tart, but a file
/// that somebody changed may lack it too. The runtime that has the instance is asked first, so that a guess removes nothing
/// from another one.
fn found_on(id: &InstanceId, listed: &Listed) -> RuntimeId {
    let has = |runtime: &RuntimeId| listed.get(runtime).is_some_and(|listed| listed.contains(id));
    let others = RuntimeId::ALL.iter().copied().find(has);
    others.filter(|_| !has(&RuntimeId::Tart)).unwrap_or(RuntimeId::Tart)
}

/// An instance that exists is past `cloning`, and one that was `warm` has to show that it still boots. A record without a
/// runtime is from a build that did not write it. A terminal record stays so, and its teardown is tried again.
fn updated(mut record: VmRecord, runtime: RuntimeId) -> VmRecord {
    if matches!(record.phase, VmPhase::Cloning | VmPhase::Warm) {
        record.phase = VmPhase::Booting;
    }
    record.set_runtime_id(Some(runtime));
    record
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Timestamp;

    use super::*;

    const KNOWN: &str = "kinhin-1797000000-a1b2c3d4";

    fn now() -> Timestamp {
        Timestamp::from_unix_seconds(1_797_000_000.0).unwrap()
    }

    fn record(id: &str, phase: VmPhase) -> VmRecord {
        let mut record = VmRecord::new(id, phase, now());
        record.set_runtime_id(Some(RuntimeId::Docker));
        record
    }

    fn id(name: &str) -> InstanceId {
        InstanceNaming::default().existing_instance_id(name).unwrap()
    }

    fn unclaimed(id: &InstanceId, runtime: RuntimeId) -> VmRecord {
        let mut record = VmRecord::new(id.as_str(), VmPhase::Registering, now());
        record.set_runtime_id(Some(runtime));
        record
    }

    fn docker(ids: &[InstanceId]) -> Listed {
        Listed::from([(RuntimeId::Docker, ids.to_vec())])
    }

    fn phases(sorted: &Sorted) -> Vec<(&str, VmPhase)> {
        sorted
            .kept
            .iter()
            .map(|(id, record)| (id.as_str(), record.phase))
            .collect()
    }

    /// `FleetRecoveryTests`: what each phase becomes when the instance is still there. Swift drops a record that is
    /// `deleting` or `failed` and takes the instance over as a new one; here its teardown goes on.
    #[test]
    fn a_record_goes_on_from_its_phase() {
        use VmPhase::{Booting, Busy, Cloning, Deleting, Failed, Ready, Registering, Warm};
        for (before, after) in [
            (Cloning, Booting),
            (Booting, Booting),
            (Warm, Booting),
            (Registering, Registering),
            (Ready, Ready),
            (Busy, Busy),
            (Deleting, Deleting),
            (Failed, Failed),
        ] {
            let sorted = sort(
                vec![record(KNOWN, before)],
                &docker(&[id(KNOWN)]),
                &InstanceNaming::default(),
                unclaimed,
            );
            assert_eq!(phases(&sorted), [(KNOWN, after)], "{before:?}");
        }
    }

    #[test]
    fn a_record_whose_instance_is_gone_is_dropped_unless_nobody_can_tell() {
        let mut old = record("kinhin-old", VmPhase::Ready);
        old.runtime = None;
        let records = vec![record(KNOWN, VmPhase::Busy), old];

        let empty = Listed::from([(RuntimeId::Docker, vec![]), (RuntimeId::Tart, vec![])]);
        let sorted = sort(records.clone(), &empty, &InstanceNaming::default(), unclaimed);
        assert_eq!(phases(&sorted), []);
        assert_eq!(sorted.notes.len(), 2);

        let sorted = sort(records, &Listed::new(), &InstanceNaming::default(), unclaimed);
        assert_eq!(
            phases(&sorted),
            [(KNOWN, VmPhase::Busy), ("kinhin-old", VmPhase::Ready)]
        );
        assert_eq!(sorted.kept[1].1.runtime.as_deref(), Some("tart"));
        assert_eq!(sorted.notes, [""; 0]);
    }

    #[test]
    fn a_record_without_a_runtime_belongs_to_the_one_that_has_its_instance() {
        use RuntimeId::{AppleContainer, Docker, Tart};
        let mut old = record("kinhin-old", VmPhase::Ready);
        old.runtime = None;
        let on = |runtimes: &[(RuntimeId, bool)]| {
            let ids = |has: &bool| if *has { vec![id("kinhin-old")] } else { Vec::new() };
            let listed = runtimes.iter().map(|(runtime, has)| (*runtime, ids(has))).collect();
            let sorted = sort(vec![old.clone()], &listed, &InstanceNaming::default(), unclaimed);
            sorted.kept.first().and_then(|(_, record)| record.runtime_id())
        };
        assert_eq!(on(&[(Docker, true), (Tart, false)]), Some(Docker));
        assert_eq!(on(&[(AppleContainer, true)]), Some(AppleContainer));
        assert_eq!(on(&[(Docker, true), (AppleContainer, true), (Tart, true)]), Some(Tart));
        // Tart may have it when it does not say.
        assert_eq!(on(&[(Docker, false)]), Some(Tart));
        assert_eq!(on(&[(Docker, false), (Tart, false)]), None);
        // No proof, but the record alone goes, and nothing on a runtime.
        assert_eq!(on(&[(Tart, false)]), None);
    }

    /// `FleetEngineTests.testRecoveryAdoptsOrphanVMAndDropsStaleRecord`, except that one a person named is left alone.
    #[test]
    fn an_instance_without_a_record_gets_one_when_kinhin_named_it() {
        const LOST: &str = "kinhin-1797000001-00000000";
        let listed = [id(KNOWN), id("kinhin-mine"), id(LOST)];
        let records = vec![record(KNOWN, VmPhase::Ready), record("../etc", VmPhase::Ready)];
        let sorted = sort(records, &docker(&listed), &InstanceNaming::default(), unclaimed);
        assert_eq!(phases(&sorted), [(KNOWN, VmPhase::Ready), (LOST, VmPhase::Registering)]);
        assert_eq!(sorted.kept[1].1.platform, None);
        assert_eq!(
            sorted.notes,
            [
                "dropping a record without a valid name: \"../etc\"",
                "no record of kinhin-1797000001-00000000; asking every forge whether it runs a job",
            ]
        );
    }

    /// Each instance is looked for where it was started, and one runtime that does not answer proves nothing about the
    /// other.
    #[test]
    fn a_record_belongs_to_its_runtime() {
        const LOST: &str = "kinhin-1797000001-00000000";
        let mut host = record(KNOWN, VmPhase::Busy);
        host.set_runtime_id(Some(RuntimeId::Host));
        let runtimes = |listed: Listed| {
            let sorted = sort(vec![host.clone()], &listed, &InstanceNaming::default(), unclaimed);
            let kept = sorted.kept.iter();
            kept.map(|(id, record)| (id.to_string(), record.runtime_id()))
                .collect::<Vec<_>>()
        };
        let here = (KNOWN.to_owned(), Some(RuntimeId::Host));
        let lost = (LOST.to_owned(), Some(RuntimeId::Host));
        let on_host = Listed::from([(RuntimeId::Host, vec![id(KNOWN), id(LOST)])]);
        assert_eq!(runtimes(on_host), [here.clone(), lost]);
        assert_eq!(runtimes(docker(&[])), [here]);
        assert_eq!(runtimes(Listed::from([(RuntimeId::Host, vec![])])), []);
    }
}
