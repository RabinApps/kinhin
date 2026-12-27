//! The instances that nobody looks after any more.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use kinhin_config::Config;
use kinhin_domain::{HostSandboxMode, InstanceId, InstanceNaming, Runtime, RuntimeId};
use kinhin_fleet::ImageSource as _;
use kinhin_runtimes::InstanceLedger;

use super::{Cleanup, CleanupPlan, Fleet, LeftInstance, Orphans};
use crate::tasks::usual_docker;
use crate::{Refusal, Workshop, instance_ledger};

/// Who made an instance. Its name follows from that.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Maker {
    Fleet,
    Tasks,
}

/// Where instances can be.
struct Place {
    maker: Maker,
    runtime: Arc<dyn Runtime>,
}

/// What the records say about an instance.
struct Owned {
    maker: Maker,
    runtime: RuntimeId,
    keeps_runner_outside: bool,
}

/// What the records say about all of them.
struct Records {
    owned: BTreeMap<String, Owned>,
    /// Those that a process still uses.
    live: BTreeSet<String>,
}

/// An instance that is there, with what removes it.
struct Found {
    instance: LeftInstance,
    id: InstanceId,
    runtime: Arc<dyn Runtime>,
}

/// What was found where.
#[derive(Default)]
struct Survey {
    owned: Vec<Found>,
    scratch_vms: Vec<String>,
    /// They look like kinhin's, but nothing proves it.
    strays: Vec<String>,
    /// Those that a process looks after.
    in_use: Vec<String>,
    /// Those with a record that nobody could look for, each with a sentence that says why.
    unseen: Vec<(String, String)>,
    /// Whether nobody knows which VMs there are.
    lacks_vms: bool,
}

impl Cleanup {
    pub(super) async fn look_for_orphans(&self, config: Option<&Config>) -> Result<Orphans, Refusal> {
        self.survey(config).await.map(|survey| Orphans {
            instances: survey.owned.into_iter().map(|found| found.instance).collect(),
            scratch_vms: survey.scratch_vms,
            strays: survey.strays,
            unseen: survey.unseen.into_iter().map(|(_, why)| why).collect(),
        })
    }

    pub(super) async fn look_at_instances(
        &self,
        config: Option<&Config>,
        fleet: Fleet,
        plan: &mut CleanupPlan,
    ) -> Result<(), Refusal> {
        let survey = self.survey(config).await?;
        let instances = survey.owned.into_iter().map(|found| found.instance);
        if fleet == Fleet::Nobody {
            plan.instances = instances.collect();
        } else if let names = of_running_fleet(instances, survey.in_use)
            && !names.is_empty()
        {
            let text = format!("the daemon looks after {}, so they stay", names.join(", "));
            let hint = "`kinhin stop` removes them once their jobs have ended";
            plan.notes.push(format!("{text}; {hint}"));
        }
        plan.scratch_vms = survey.scratch_vms;
        if !survey.strays.is_empty() {
            let text = "named like instances of kinhin, but no record here says that it made them, so they stay";
            plan.notes.push(format!("{text}: {}", survey.strays.join(", ")));
        }
        plan.notes.extend(survey.unseen.into_iter().map(|(_, why)| why));
        Ok(())
    }

    /// Removes the instances of `plan` that are still nobody's.
    pub(super) async fn remove_instances(
        &self,
        config: Option<&Config>,
        plan: &CleanupPlan,
        left: &mut Vec<String>,
    ) -> Result<(), Refusal> {
        if plan.instances.is_empty() {
            return Ok(());
        }
        // Looked at again: the user may have thought about it for an hour.
        let survey = self.survey(config).await?;
        let is_planned = |name: &String| plan.instances.iter().any(|instance| instance.name == *name);
        let unseen = survey.unseen.into_iter().filter(|(name, _)| is_planned(name));
        left.extend(unseen.map(|(_, why)| why));
        for (names, why) in [
            (
                survey.strays,
                "its record is gone, so nothing says any more that kinhin made it",
            ),
            (survey.in_use, "something uses it again"),
        ] {
            let names = names.into_iter().filter(is_planned);
            left.extend(names.map(|name| format!("{name} stays: {why}")));
        }
        let mut found = survey.owned;
        found.retain(|found| plan.instances.contains(&found.instance));
        let names: BTreeSet<String> = found.iter().map(|found| found.instance.name.clone()).collect();
        // From here on no other process removes those that have a lease.
        let ledger = Arc::new(ledger(&self.workshop));
        let taking = Arc::clone(&ledger);
        let take = move |_: &Workshop| {
            let taken = taking.take_over_dead(|lease| names.contains(&lease.name));
            Ok(taken.map(drop)?)
        };
        self.workshop.away(take).await.flatten()?;
        let mut ends = Vec::new();
        for Found { instance, id, runtime } in found {
            let removed = runtime.teardown(&id).await;
            let is_gone = removed.is_ok();
            if let Err(error) = removed {
                let why = self.workshop.without_secrets(&error.to_string(), config);
                left.push(format!("could not remove {}: {why}", instance.name));
            }
            ends.push((instance.name, is_gone));
        }
        let release = move |_: &Workshop| {
            for (name, is_gone) in ends {
                if is_gone {
                    ledger.release(&name);
                } else {
                    ledger.release_keeping_record(&name);
                }
            }
        };
        self.workshop.away(release).await
    }

    /// Removes the VMs in which an image was being made, unless one is being made now.
    pub(super) async fn remove_scratch_vms(&self, config: Option<Config>, plan: &CleanupPlan, left: &mut Vec<String>) {
        if plan.scratch_vms.is_empty() {
            return;
        }
        self.workshop.images_for(config.clone()).sweep().await;
        // What fails is in the log. What counts is what is still there.
        let still_there = match self.survey(config.as_ref()).await {
            Ok(survey) if !survey.lacks_vms => survey.scratch_vms,
            _ => plan.scratch_vms.clone(),
        };
        let still_there: Vec<_> = still_there
            .into_iter()
            .filter(|name| plan.scratch_vms.contains(name))
            .collect();
        if !still_there.is_empty() {
            let names = still_there.join(", ");
            left.push(format!(
                "{names} stay: an image is being made now, or Tart did not remove them (see the log)"
            ));
        }
    }

    /// Looks at every runtime.
    async fn survey(&self, config: Option<&Config>) -> Result<Survey, Refusal> {
        let mut seen = Vec::new();
        for place in self.places(config) {
            let ids = place.runtime.existing_instance_ids().await;
            seen.push((place, ids));
        }
        // After that: a record is written before its instance is made, so each of kinhin's that was seen has one.
        let Records { mut owned, live } = self.workshop.away(records).await.flatten()?;
        let mut survey = Survey::default();
        let mut problems = Vec::new();
        for (place, ids) in seen {
            let runtime = place.runtime.id();
            match ids {
                Ok(ids) => {
                    for id in ids {
                        if live.contains(id.as_str()) {
                            survey.in_use.push(id.as_str().to_owned());
                        } else {
                            survey.sort(id, &place, &mut owned);
                        }
                    }
                    // The others of this place are gone.
                    owned.retain(|_, owned| !(owned.maker == place.maker && owned.runtime == runtime));
                }
                Err(error) => problems.push((place.maker, runtime, error.to_string())),
            }
        }
        survey.lacks_vms = problems.iter().any(|(_, runtime, _)| *runtime == RuntimeId::Tart);
        survey
            .owned
            .sort_by(|one, other| one.instance.name.cmp(&other.instance.name));
        survey.unseen = owned
            .into_iter()
            .filter(|(name, _)| !live.contains(name))
            .map(|(name, owned)| {
                let mut problems = problems.iter();
                let problem = problems.find(|(maker, runtime, _)| (*maker, *runtime) == (owned.maker, owned.runtime));
                let why = problem.map_or("the config does not say how to look for it", |(.., why)| why);
                let why = self.workshop.without_secrets(why, config);
                let text = format!("{name} may still be there: {why}");
                (name, text)
            })
            .collect();
        Ok(survey)
    }

    fn places(&self, config: Option<&Config>) -> Vec<Place> {
        let outside = &self.workshop.outside;
        let docker = config
            .and_then(|config| config.docker.clone())
            .unwrap_or_else(usual_docker);
        let of_fleet = [
            Some(outside.runtime(&docker, 0)),
            config.and_then(|config| outside.apple_runtime(config)),
            config.and_then(|config| outside.tart_runtime(config).map(|vms| -> Arc<dyn Runtime> { vms })),
            self.workshop.hyperv(config),
            Some(outside.host_runtime(HostSandboxMode::Unisolated)),
        ];
        let of_fleet = of_fleet.into_iter().flatten().map(|runtime| Place {
            maker: Maker::Fleet,
            runtime,
        });
        let of_tasks = Place {
            maker: Maker::Tasks,
            runtime: outside.task_runtime(&docker, false),
        };
        of_fleet.chain([of_tasks]).collect()
    }
}

impl Survey {
    /// Puts `id`, which is at `place`, where it belongs, and takes it out of `owned`.
    fn sort(&mut self, id: InstanceId, place: &Place, owned: &mut BTreeMap<String, Owned>) {
        let name = id.as_str().to_owned();
        let runtime = place.runtime.id();
        let is_here = |owned: &Owned| owned.maker == place.maker && owned.runtime == runtime;
        if owned.get(&name).is_some_and(is_here) {
            let keeps_runner_outside = owned.remove(&name).is_some_and(|owned| owned.keeps_runner_outside);
            self.owned.push(Found {
                instance: LeftInstance {
                    keeps_runner_outside: keeps_runner_outside || place.runtime.keeps_runner_outside(&id),
                    name,
                    runtime,
                },
                id,
                runtime: Arc::clone(&place.runtime),
            });
        } else if runtime == RuntimeId::Tart && InstanceNaming::bakes().is_ours(&name) {
            // Only a bake names a VM like that, and whoever makes images holds a lock that the removal needs.
            self.scratch_vms.push(name);
        } else {
            self.strays.push(name);
        }
    }
}

/// The names of the instances that a running fleet looks after: those it holds a lease on, and `instances`, whose lease it
/// has yet to take. The tasks look after their own.
fn of_running_fleet(instances: impl Iterator<Item = LeftInstance>, in_use: Vec<String>) -> Vec<String> {
    let tasks = InstanceNaming::tasks();
    let held = in_use.into_iter().filter(|name| !tasks.is_ours(name));
    let mut names: Vec<_> = instances.map(|instance| instance.name).chain(held).collect();
    names.sort();
    names
}

fn ledger(workshop: &Workshop) -> InstanceLedger {
    instance_ledger(&workshop.paths, &workshop.os, &workshop.log)
}

/// What the fleet and the tasks wrote down. A record without a runtime is from a build that had only Tart.
fn records(workshop: &Workshop) -> Result<Records, Refusal> {
    let of_fleet = workshop
        .instance_records()
        .map_err(Refusal::new)?
        .into_iter()
        .map(|record| {
            let owned = Owned {
                maker: Maker::Fleet,
                runtime: record.runtime_id().unwrap_or(RuntimeId::Tart),
                keeps_runner_outside: record.outside_runner == Some(true),
            };
            (record.id, owned)
        });
    let ledger = ledger(workshop);
    let live = ledger.live()?.into_iter().map(|lease| lease.name).collect();
    let tasks = InstanceNaming::tasks();
    let of_ledger = ledger.recorded()?.into_iter().map(|lease| {
        let owned = Owned {
            maker: if tasks.is_ours(&lease.name) {
                Maker::Tasks
            } else {
                Maker::Fleet
            },
            runtime: lease.runtime,
            keeps_runner_outside: false,
        };
        (lease.name, owned)
    });
    // The fleet knows more about its own.
    let owned = of_ledger.chain(of_fleet).collect();
    Ok(Records { owned, live })
}
