//! Which instances to start for the queue and for `min_runners`.

use std::cmp::Reverse;
use std::collections::BTreeMap;

use kinhin_domain::RuntimeId;

use super::capacity::Headroom;
use super::instance::{Fleet, Planned};
use super::member::Member;
use super::{Input, SlotReason};

/// The runtime of the next instance: the first of `pinned` that has unmet demand and room, else the one that can take the
/// most of its unmet demand, and the first by name among equals. `fallback` without any unmet demand. `None` when no
/// runtime with unmet demand has room: an instance elsewhere could not take those jobs.
fn select_runtime(
    unmet: &BTreeMap<RuntimeId, i64>,
    headroom: impl Fn(RuntimeId) -> Headroom,
    fallback: RuntimeId,
    pinned: &[RuntimeId],
) -> Option<RuntimeId> {
    if unmet.is_empty() {
        return Some(fallback);
    }
    let with_room: Vec<(i64, RuntimeId)> = unmet
        .iter()
        .map(|(runtime, count)| (headroom(*runtime).admit(*count), *runtime))
        .filter(|(fitting, _)| *fitting > 0)
        .collect();
    let has_room = |pinned: &&RuntimeId| with_room.iter().any(|(_, runtime)| runtime == *pinned);
    pinned.iter().find(has_room).copied().or_else(|| {
        let most = with_room
            .iter()
            .max_by_key(|(fitting, runtime)| (*fitting, Reverse(runtime.as_str())));
        most.map(|(_, runtime)| *runtime)
    })
}

impl Input {
    /// Up to `limit` instances to start, in order. Fewer when no runtime can take the next one.
    pub(super) fn queue_slots(&self, fleet: &Fleet<'_>, limit: usize) -> Vec<Planned<'_>> {
        let mut instances = fleet.active.clone();
        let mut planned = Vec::new();
        // Set once jobs wait for container pools and none of those fits, although the count allows more containers.
        let mut containers_full = false;
        while planned.len() < limit {
            let unmet = self.unmet(&instances);
            let is_full = |runtime| containers_full && runtime == RuntimeId::AppleContainer;
            let headroom = |runtime| {
                if is_full(runtime) {
                    Headroom::NONE
                } else {
                    self.headroom(runtime, &instances, fleet.reserved_on(runtime))
                }
            };
            let Some(runtime) = select_runtime(&unmet, headroom, self.default_runtime, &self.pins.runtimes) else {
                break;
            };
            let may_top_up = || !is_full(runtime) && self.may_top_up(runtime, &instances, fleet.reserved_on(runtime));
            if unmet.is_empty() && !may_top_up() {
                break;
            }
            let name = if runtime == RuntimeId::Tart {
                self.choose_tart_image(&instances)
            } else if runtime == RuntimeId::AppleContainer && !self.containers.pools.is_empty() {
                let Some(pool) = self.choose_container_pool(&instances) else {
                    containers_full = true;
                    continue;
                };
                pool
            } else {
                ""
            };
            let member = Member::new(runtime, name);
            let next = Planned {
                account: self.account_for(member, &instances),
                member,
                reason: SlotReason::Fleet,
                claim: None,
            };
            instances.push(self.started(&next));
            planned.push(next);
        }
        planned
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use RuntimeId::{AppleContainer, Docker, Host, Tart};

    // ScalePlanTests, QueuePinTests and RuntimeRoutingTests, the cases of `ScalePlan.selectRuntime`
    #[test]
    fn the_runtime_with_the_most_unmet_demand_in_its_room_is_next() {
        for (unmet, room, pinned, expected) in [
            (
                &[(Tart, 1), (AppleContainer, 2)][..],
                &[][..],
                &[][..],
                Some(AppleContainer),
            ),
            (
                &[(Tart, 1), (AppleContainer, 2)],
                &[(AppleContainer, 0)],
                &[],
                Some(Tart),
            ),
            // What fits counts, not what waits.
            (
                &[(Tart, 2), (AppleContainer, 5)],
                &[(AppleContainer, 1)],
                &[],
                Some(Tart),
            ),
            // Equal: by name, which is not the order in which the runtimes are declared.
            (&[(Tart, 1), (Host, 1), (Docker, 1)], &[], &[], Some(Docker)),
            // Nothing waits: the fallback.
            (&[], &[], &[Tart], Some(Host)),
            (&[(Tart, 1)], &[(Tart, 0)], &[], None),
            // Pins, in their order.
            (&[(Tart, 1), (AppleContainer, 5)], &[], &[Tart], Some(Tart)),
            (
                &[(Tart, 1), (AppleContainer, 5)],
                &[(Tart, 0)],
                &[Tart],
                Some(AppleContainer),
            ),
            (&[(AppleContainer, 2)], &[], &[Tart], Some(AppleContainer)),
            (
                &[(Tart, 1), (Docker, 1), (AppleContainer, 9)],
                &[],
                &[Docker, Tart],
                Some(Docker),
            ),
            (
                &[(Tart, 1), (Docker, 1), (AppleContainer, 9)],
                &[],
                &[Tart, Docker],
                Some(Tart),
            ),
            (&[(Docker, 1), (AppleContainer, 9)], &[], &[Tart, Docker], Some(Docker)),
        ] {
            let room: BTreeMap<RuntimeId, i64> = room.iter().copied().collect();
            let headroom = |runtime| {
                room.get(&runtime)
                    .map_or(Headroom::Unlimited, |room| Headroom::Instances(*room))
            };
            let unmet = unmet.iter().copied().collect();
            assert_eq!(
                select_runtime(&unmet, headroom, Host, pinned),
                expected,
                "{unmet:?} {room:?} {pinned:?}"
            );
        }
    }
}
