//! Which idle instances to delete.

use kinhin_domain::{RuntimeId, VmPhase};

use super::Input;
use super::instance::Instance;

impl Input {
    /// The instances that may be deleted to give the host back: every warm VM, then the idle instances beyond what the
    /// queue, `min_runners` and the `min_idle` floors keep.
    #[must_use]
    pub fn idle_reclaimable(&self) -> Vec<String> {
        let (_, sized) = self.match_sized();
        let mut ids = self.without_sized_jobs().ordinary_reclaimable();
        ids.extend(sized);
        ids
    }

    fn ordinary_reclaimable(&self) -> Vec<String> {
        let fleet = self.fleet();
        let surplus = super::count(&fleet.active) - self.desired() - fleet.retiring();
        let mut ids: Vec<String> = fleet.warm.iter().map(|warm| warm.id.to_owned()).collect();
        ids.extend(self.surplus_instances(&fleet.active, surplus));
        ids
    }

    /// Up to `surplus` ready instances to delete, oldest first. Never one whose removal leaves queued jobs worse served
    /// or a `min_idle` floor short, nor a retiring one, which goes when its replacement is there.
    pub(super) fn surplus_instances(&self, active: &[Instance<'_>], surplus: i64) -> Vec<String> {
        let mut idle: Vec<Instance<'_>> = active.to_vec();
        idle.retain(|instance| instance.phase == VmPhase::Ready && !instance.is_retiring);
        idle.sort_by_key(|instance| instance.created_at);
        let limit = super::at_least_none(surplus);
        let mut remaining = active.to_vec();
        let mut deleted = Vec::new();
        for instance in idle {
            if deleted.len() >= limit {
                break;
            }
            let mut without = remaining.clone();
            without.retain(|other| other.id != instance.id);
            if self.keeps_demand(instance.member.runtime, &remaining, &without)
                && self.idle_shortfall(instance.member, &without) == 0
            {
                remaining = without;
                deleted.push(instance.id.to_owned());
            }
        }
        deleted
    }

    /// Whether the queued jobs on `runtime` are no worse served by `without` than by `remaining`. Where members are told
    /// apart, a job may wait before and after: an idle runner of another image or pool cannot take it, and removing that
    /// runner makes room. Elsewhere no job may be left waiting.
    pub(super) fn keeps_demand(
        &self,
        runtime: RuntimeId,
        remaining: &[Instance<'_>],
        without: &[Instance<'_>],
    ) -> bool {
        let unmet = |instances| self.unmet(instances).get(&runtime).copied().unwrap_or(0);
        let has_pools = runtime == RuntimeId::AppleContainer && !self.containers.pools.is_empty();
        let before = if has_pools || self.tells_images_apart() {
            unmet(remaining)
        } else {
            0
        };
        unmet(without) <= before
    }
}
