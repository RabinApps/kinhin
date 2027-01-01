//! How many of the planned instances the free disk can hold.

use kinhin_domain::RuntimeId;

use super::Slot;

/// The free disk.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Disk {
    /// What is free, in GB.
    pub free_gb: i64,
    /// What must stay free, in GB.
    pub reserve_gb: i64,
}

/// The slots the disk can hold.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DiskAdmission {
    /// The slots to go on with, in order.
    pub admitted: Vec<Slot>,
    /// The first slot that did not fit.
    pub blocked: Option<DiskShortage>,
}

/// An instance the disk cannot hold.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DiskShortage {
    /// Where it would run.
    pub runtime: RuntimeId,
    /// What is free, in GB.
    pub available_gb: i64,
    /// What it needs with the reserve, in GB.
    pub needed_gb: i64,
}

/// Admits `slots` while the disk can hold them, each new instance at its own size in GB. The first that does not fit ends
/// the new instances. Host slots and claims of warm VMs need no new disk and are always admitted.
#[must_use]
pub fn admit_by_disk(slots: Vec<Slot>, disk: Disk, instance_gb: impl Fn(&Slot) -> i64) -> DiskAdmission {
    let mut available_gb = disk.free_gb;
    let mut admission = DiskAdmission {
        admitted: Vec::new(),
        blocked: None,
    };
    for slot in slots {
        if slot.runtime != RuntimeId::Host && slot.claim.is_none() {
            if admission.blocked.is_some() {
                continue;
            }
            let size_gb = instance_gb(&slot);
            let needed_gb = size_gb + disk.reserve_gb;
            if available_gb < needed_gb {
                admission.blocked = Some(DiskShortage {
                    runtime: slot.runtime,
                    available_gb,
                    needed_gb,
                });
                continue;
            }
            available_gb -= size_gb;
        }
        admission.admitted.push(slot);
    }
    admission
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scale::SlotReason;

    /// A slot on Tart, unless the name says otherwise: `host`, `claim:<id>`, or an image.
    fn slot(name: &str) -> Slot {
        let claim = name.strip_prefix("claim:").map(str::to_owned);
        let is_image = claim.is_none() && !name.is_empty() && name != "host";
        Slot {
            account: "github".to_owned(),
            runtime: if name == "host" {
                RuntimeId::Host
            } else {
                RuntimeId::Tart
            },
            image: is_image.then(|| name.to_owned()),
            pool: None,
            claim,
            waits: false,
            reason: SlotReason::Fleet,
            size: None,
        }
    }

    // ScalePlanTests, "Disk"
    #[test]
    fn new_instances_are_admitted_until_one_does_not_fit() {
        let short = |available_gb, needed_gb| {
            Some(DiskShortage {
                runtime: RuntimeId::Tart,
                available_gb,
                needed_gb,
            })
        };
        for (names, free_gb, admitted, blocked) in [
            // 130, 80, then 30, which is less than 50 + 20.
            (&["", "", ""][..], 130, &["", ""][..], short(30, 70)),
            // A named image costs its own disk: 100 of the 130.
            (&["xcode", ""], 130, &["xcode"], short(30, 70)),
            (&["host", ""], 10, &["host"], short(10, 70)),
            // Claims are never held back, also behind a new instance that does not fit.
            (
                &["", "claim:1", "", "claim:2"],
                60,
                &["claim:1", "claim:2"],
                short(60, 70),
            ),
            // Nor do they spend the disk of the next clone.
            (&["claim:1", ""], 70, &["claim:1", ""], None),
        ] {
            let slots = |names: &[&str]| names.iter().map(|name| slot(name)).collect::<Vec<_>>();
            let disk = Disk {
                free_gb,
                reserve_gb: 20,
            };
            let admission = admit_by_disk(slots(names), disk, |slot| if slot.image.is_some() { 100 } else { 50 });
            assert_eq!(admission.admitted, slots(admitted), "{names:?}");
            assert_eq!(admission.blocked, blocked, "{names:?}");
        }
    }
}
