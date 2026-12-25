//! Where the jobs run that ask for a general name (`placement:`). `FleetEngine+Placement.swift`.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId;
use kinhin_plan::placement::{Placed, Placement, Target};
use kinhin_plan::scale::{IdleKey, Room};

use super::demand::Demand;
use super::queue::{Answer, queue_key};
use crate::fleet::Fleet;
use crate::refusals::Refusals;
use crate::settings::General;

impl Fleet {
    /// Gives each job in `answers` that asks for a general name the runtime and the labels of one target with room, as if it
    /// had asked for that. Returns the [keys](queue_key) of those that no target can serve; they stay as they are.
    pub(super) fn place_general_jobs(&self, answers: &mut [Answer]) -> BTreeSet<String> {
        let mut nowhere = BTreeSet::new();
        let Some(general) = &self.parts.settings.general else {
            return nowhere;
        };
        // The limits exactly as the plan sees them.
        let input = self.plan_input(&Demand::default());
        let named = self.placed_by_name(answers, general);
        let mut room = Room::new(&input);
        for key in &named {
            // Without room it waits, and takes none from the others.
            room.claim(key);
        }
        let refusals = self.refusals();
        for answer in answers.iter_mut().filter(|answer| !answer.is_refused) {
            let usable = |target: &&Target| self.may_use(&answer.account, &target.key, &refusals);
            let placement = Placement::new(general.targets.iter().filter(usable), &general.sizes);
            for job in &mut answer.jobs {
                let asked = job.labels.as_deref().unwrap_or_default();
                match placement.place(asked, |target| job.is_assigned || room.claim(&target.key)) {
                    Placed::AsLabeled => {}
                    Placed::On(target) => {
                        job.runtime_hint = Some(target.key.on());
                        job.labels = Some(target.labels.clone());
                    }
                    Placed::Nowhere => {
                        nowhere.insert(queue_key(&answer.account, job));
                    }
                }
            }
        }
        nowhere
    }

    /// Where the waiting jobs run that name their place. They claim it first, so that no general job takes it from them.
    fn placed_by_name(&self, answers: &[Answer], general: &General) -> Vec<IdleKey> {
        let settings = &self.parts.settings;
        let placement = Placement::new(&general.targets, &general.sizes);
        let mut keys = Vec::new();
        for Answer { account, jobs, .. } in answers.iter().filter(|answer| !answer.is_refused) {
            let named = jobs
                .iter()
                .filter(|job| !job.is_assigned && !placement.is_general(job.labels.as_deref().unwrap_or_default()));
            keys.extend(named.filter_map(|job| {
                let runtime = settings.runtime_for(account, job).ok()?;
                settings.key_for(job, runtime)
            }));
        }
        keys
    }

    /// Whether a runner of `account` could start on `key` now, if there was room. What the plan leaves out is no target.
    fn may_use(&self, account: &str, key: &IdleKey, refusals: &Refusals) -> bool {
        let pool = key.name().filter(|_| key.on() == RuntimeId::AppleContainer);
        !refusals.refuse(account, key.on()) && !refusals.refuse_pool(account, pool) && self.has_image(key)
    }
}

/// What the status says of a job that asks for `labels` and that no target can serve.
pub(super) fn no_target(labels: &[String]) -> String {
    format!(
        "no target can serve [{}]: check placement.sizes, the pools' sizes and that their images are prepared",
        labels.join(", ")
    )
}
