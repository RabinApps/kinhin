//! Which records and which instances belong together.

use kinhin_domain::{InstanceId, InstanceNaming, RuntimeId, VmPhase, VmRecord};

/// What a restart found.
#[derive(Debug, Default, PartialEq)]
pub(super) struct Sorted {
    /// The records that stay, brought up to date.
    pub(super) kept: Vec<(InstanceId, VmRecord)>,
    /// Instances that kinhin made and has no record of.
    pub(super) unknown: Vec<InstanceId>,
    /// What was dropped, for the log.
    pub(super) notes: Vec<String>,
}

/// Sorts `records` by the instances that exist. `listed` is `None` when nobody could say which do: that is no proof that
/// one is gone.
pub(super) fn sort(records: Vec<VmRecord>, listed: Option<&[InstanceId]>, naming: &InstanceNaming) -> Sorted {
    let mut sorted = Sorted::default();
    for record in records {
        let Ok(id) = naming.existing_instance_id(&record.id) else {
            sorted
                .notes
                .push(format!("dropping a record without a valid name: {:?}", record.id));
            continue;
        };
        let is_ours = record.runtime_id().is_none_or(|runtime| runtime == RuntimeId::Docker);
        let is_there = listed.map_or(is_ours, |listed| listed.contains(&id));
        if is_there {
            sorted.kept.push((id, updated(record)));
        } else {
            sorted
                .notes
                .push(format!("record for {id} has no matching instance; dropping"));
        }
    }
    let is_unknown =
        |id: &&InstanceId| naming.is_generated(id.as_str()) && !sorted.kept.iter().any(|(kept, _)| kept == *id);
    sorted.unknown = listed.unwrap_or_default().iter().filter(is_unknown).cloned().collect();
    sorted
}

/// An instance that exists is past `cloning`, and one that was `warm` has to show that it still boots. A record without a
/// runtime is from a build that did not write it. A terminal record stays so, and its teardown is tried again.
fn updated(mut record: VmRecord) -> VmRecord {
    if matches!(record.phase, VmPhase::Cloning | VmPhase::Warm) {
        record.phase = VmPhase::Booting;
    }
    record.set_runtime_id(Some(RuntimeId::Docker));
    record
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Timestamp;

    use super::*;

    const KNOWN: &str = "kinhin-1797000000-a1b2c3d4";

    fn record(id: &str, phase: VmPhase) -> VmRecord {
        let mut record = VmRecord::new(id, phase, Timestamp::from_unix_seconds(1_797_000_000.0).unwrap());
        record.set_runtime_id(Some(RuntimeId::Docker));
        record
    }

    fn id(name: &str) -> InstanceId {
        InstanceNaming::default().existing_instance_id(name).unwrap()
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
                Some(&[id(KNOWN)]),
                &InstanceNaming::default(),
            );
            assert_eq!(phases(&sorted), [(KNOWN, after)], "{before:?}");
            assert_eq!(sorted.unknown, []);
        }
    }

    #[test]
    fn a_record_whose_instance_is_gone_is_dropped_unless_nobody_can_tell() {
        let mut old = record("kinhin-old", VmPhase::Ready);
        old.runtime = None;
        let mut foreign = record("kinhin-vm", VmPhase::Ready);
        foreign.set_runtime_id(Some(RuntimeId::Tart));
        let records = vec![record(KNOWN, VmPhase::Busy), old, foreign];

        let sorted = sort(records.clone(), Some(&[]), &InstanceNaming::default());
        assert_eq!(phases(&sorted), []);
        assert_eq!(sorted.notes.len(), 3);

        let sorted = sort(records, None, &InstanceNaming::default());
        assert_eq!(
            phases(&sorted),
            [(KNOWN, VmPhase::Busy), ("kinhin-old", VmPhase::Ready)]
        );
        assert_eq!(sorted.kept[1].1.runtime.as_deref(), Some("docker"));
        assert_eq!(
            sorted.notes,
            ["record for kinhin-vm has no matching instance; dropping"]
        );
    }

    /// `FleetEngineTests.testRecoveryAdoptsOrphanVMAndDropsStaleRecord`, except that one a person named is left alone.
    #[test]
    fn only_names_kinhin_makes_are_unknown_instances() {
        let listed = [id(KNOWN), id("kinhin-mine"), id("kinhin-1797000001-00000000")];
        let records = vec![record(KNOWN, VmPhase::Ready), record("../etc", VmPhase::Ready)];
        let sorted = sort(records, Some(&listed), &InstanceNaming::default());
        assert_eq!(sorted.unknown, [id("kinhin-1797000001-00000000")]);
        assert_eq!(sorted.notes, ["dropping a record without a valid name: \"../etc\""]);
    }
}
