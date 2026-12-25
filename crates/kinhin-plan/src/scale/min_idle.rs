//! `min_idle`: a floor of registered, idle runners for each runtime, Tart image and container pool, so that the forge
//! always lists a free runner for each set of labels.
//!
//! An instance counts while it starts or waits for a job. A busy one does not, so its replacement starts at once, except
//! where the demand counts running jobs: there it covers its own. The warm pool does not count, since its VMs are not
//! registered.

use kinhin_domain::RuntimeId;

use super::capacity::Headroom;
use super::instance::{Fleet, Instance, Planned};
use super::member::Member;
use super::{Input, SlotReason};

impl Input {
    /// Up to `limit` more instances, after the `planned` ones, that bring each member back to its floor. Members take
    /// turns, one instance each, so that scarce room is spread. Nothing starts without an attached forge: it could not
    /// register.
    pub(super) fn idle_top_ups<'a>(
        &'a self,
        fleet: &Fleet<'a>,
        planned: &[Planned<'a>],
        limit: usize,
    ) -> Vec<Planned<'a>> {
        let mut top_ups = Vec::new();
        if self.attached.is_empty() {
            return top_ups;
        }
        let mut instances = fleet.active.clone();
        instances.extend(planned.iter().map(|planned| self.started(planned)));
        let mut has_placed = true;
        while has_placed {
            has_placed = false;
            for member in self.min_idle.keys().map(super::IdleKey::member) {
                if top_ups.len() >= limit || !self.needs_top_up(member, &instances, fleet) {
                    continue;
                }
                let next = Planned {
                    account: self.account_for(member, &instances),
                    member,
                    reason: SlotReason::MinIdle,
                    claim: None,
                    waits: false,
                };
                instances.push(self.started(&next));
                top_ups.push(next);
                has_placed = true;
            }
        }
        top_ups
    }

    /// Whether `member` is below its floor and has room for one more.
    fn needs_top_up(&self, member: Member<'_>, instances: &[Instance<'_>], fleet: &Fleet<'_>) -> bool {
        let reserved = fleet.reserved_on(member.runtime);
        self.idle_shortfall(member, instances) > 0
            && self.headroom(member.runtime, instances, reserved) != Headroom::NONE
            && (!member.is_container_pool() || self.container_pool_fits(member.name, instances))
            && (member.runtime != RuntimeId::Tart || self.tart_image_fits(member.name, instances, &fleet.in_flight))
    }
}
