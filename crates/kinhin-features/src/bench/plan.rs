//! What a machine can run, and which runtimes each suite measures. `BenchmarkRunner.availability` and `RunPlan`.

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;

use kinhin_domain::bench::{BenchmarkOptions, BenchmarkOptionsSuite as Suite};
use kinhin_domain::{RuntimeHealth, RuntimeId};
use tokio_util::sync::CancellationToken;

use super::options::{Profile, chosen_runtimes};
use super::place::Place;
use super::{Bench, BenchError};

/// The runtimes with containers, the better one first.
const CONTAINERS: [RuntimeId; 2] = [RuntimeId::AppleContainer, RuntimeId::Docker];
/// The runtimes that are measured when nobody chooses. There are no benchmarks for Hyper-V VMs yet.
const MEASURED: [RuntimeId; 4] = [
    RuntimeId::Tart,
    RuntimeId::AppleContainer,
    RuntimeId::Docker,
    RuntimeId::Host,
];
/// The disk that an instance is taken to need when the config does not say, in GB. `ResourceProbe.defaultDiskPerVM`
const VM_DISK: i64 = 50;
const CONTAINER_DISK: i64 = 8;

/// What a runtime can do for a run.
#[derive(Clone)]
pub(super) enum Status {
    Ready(Place),
    /// It works, but the image is not there.
    NoImage(Place, String),
    Unusable(String),
}

impl Status {
    pub(super) const fn is_ready(&self) -> bool {
        matches!(self, Self::Ready(_))
    }

    /// Where instances come from, whether the image is there or not.
    pub(super) const fn place(&self) -> Option<&Place> {
        match self {
            Self::Ready(place) | Self::NoImage(place, _) => Some(place),
            Self::Unusable(_) => None,
        }
    }
}

/// The runtimes that were asked about.
pub(super) type Statuses = BTreeMap<RuntimeId, Status>;

/// One suite on one runtime.
pub(super) struct Planned {
    pub(super) suite: Suite,
    pub(super) runtime: RuntimeId,
    pub(super) status: Status,
}

impl Bench {
    /// Asks every runtime that a run could use what it can do.
    pub(super) async fn statuses(
        &self,
        options: &BenchmarkOptions,
        scratch: &Path,
        cancel: &CancellationToken,
    ) -> Result<Statuses, BenchError> {
        let mut runtimes = chosen_runtimes(options).unwrap_or_else(|| MEASURED.to_vec());
        if options.suites.contains(&Suite::Xcode) {
            runtimes.push(RuntimeId::Tart);
        }
        let mut statuses = Statuses::new();
        for runtime in runtimes.into_iter().collect::<BTreeSet<_>>() {
            let status = self.status(runtime, options.include_host, scratch, cancel).await?;
            statuses.insert(runtime, status);
        }
        Ok(statuses)
    }

    async fn status(
        &self,
        runtime: RuntimeId,
        include_host: bool,
        scratch: &Path,
        cancel: &CancellationToken,
    ) -> Result<Status, BenchError> {
        let place = match self.place(runtime, scratch) {
            Ok(place) => place,
            Err(why) => return Ok(Status::Unusable(why)),
        };
        let Some(guests) = place.runtime() else {
            if include_host {
                return Ok(Status::Ready(place));
            }
            let noun = self.noun();
            let why = format!("needs --include-host (host jobs run unisolated on this {noun})");
            return Ok(Status::Unusable(why));
        };
        let health = cancel.run_until_cancelled(guests.health()).await;
        match health.ok_or(BenchError::Cancelled)? {
            RuntimeHealth::Ready => {}
            RuntimeHealth::Missing { tool, fix } => {
                return Ok(Status::Unusable(format!("{tool} is not installed ({fix})")));
            }
            RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => return Ok(Status::Unusable(why)),
        }
        let image = self.image(runtime);
        let is_there = if runtime == RuntimeId::Tart {
            match guests.vm_images_missing(&[image.to_owned()]).await {
                Ok(missing) => missing.is_empty(),
                Err(error) => return Ok(Status::Unusable(format!("could not list images: {error}"))),
            }
        } else {
            let program = if runtime == RuntimeId::Docker {
                "docker"
            } else {
                "container"
            };
            self.ask(program, &["image", "inspect", image], cancel).await?.is_some()
        };
        if is_there {
            return Ok(Status::Ready(place));
        }
        let noun = self.noun();
        let why = format!("image '{image}' is not on this {noun} — run `kinhin image prepare` first");
        Ok(Status::NoImage(place, why))
    }

    /// The runtime that the fleet has most of its runners on. `Capacity.primaryRuntime`
    fn primary(&self) -> RuntimeId {
        let mut containers = self.config.container.iter();
        if containers.any(|container| container.enabled_pools().next().is_some()) {
            RuntimeId::AppleContainer
        } else if self.config.docker.as_ref().is_some_and(|docker| docker.enabled) {
            RuntimeId::Docker
        } else {
            RuntimeId::Tart
        }
    }

    /// Decides which runtimes each suite measures.
    pub(super) fn plan(&self, options: &BenchmarkOptions, statuses: &Statuses) -> Result<Vec<Planned>, BenchError> {
        let chosen = chosen_runtimes(options);
        // Leaving out a runtime that was asked for would hide the mistake.
        for runtime in chosen.iter().flatten() {
            match statuses.get(runtime) {
                Some(Status::NoImage(..)) if options.suites != [Suite::Video] => {
                    return Err(BenchError::ImageMissing {
                        runtime: *runtime,
                        image: self.image(*runtime).to_owned(),
                        noun: self.noun(),
                    });
                }
                Some(Status::Unusable(why)) => {
                    return Err(BenchError::RuntimeUnavailable {
                        runtime: *runtime,
                        why: why.clone(),
                    });
                }
                _ => {}
            }
        }
        let is_ready = |runtime: &RuntimeId| statuses.get(runtime).is_some_and(Status::is_ready);
        let primary = self.primary();
        let order = [primary, RuntimeId::Tart, RuntimeId::AppleContainer, RuntimeId::Docker];
        let usual = order.into_iter().find(is_ready).unwrap_or(primary);
        let runtimes = |suite: &Suite| match (suite, &chosen) {
            (Suite::Xcode, _) => vec![RuntimeId::Tart],
            (Suite::Boot, None) => MEASURED.to_vec(),
            (Suite::Video, None) => {
                // A video has an image of its own.
                let works = |runtime: &RuntimeId| statuses.get(runtime).and_then(Status::place).is_some();
                let usable = CONTAINERS.into_iter().find(works);
                vec![usable.unwrap_or(RuntimeId::AppleContainer)]
            }
            (Suite::Video, Some(chosen)) => only(chosen, |runtime| CONTAINERS.contains(runtime)),
            (Suite::Toolchains, None) => {
                let linux = CONTAINERS.into_iter().find(is_ready);
                [RuntimeId::Tart].into_iter().chain(linux).collect()
            }
            (Suite::Toolchains, Some(chosen)) => only(chosen, |runtime| *runtime != RuntimeId::Host),
            (_, Some(chosen)) => chosen.clone(),
            (_, None) => vec![usual],
        };
        let suites = Suite::KNOWN.iter().filter(|suite| options.suites.contains(suite));
        let all = suites.flat_map(|suite| runtimes(suite).into_iter().map(move |runtime| (suite, runtime)));
        let planned = all.filter_map(|(suite, runtime)| {
            statuses.get(&runtime).map(|status| Planned {
                suite: suite.clone(),
                runtime,
                status: status.clone(),
            })
        });
        let plan: Vec<Planned> = planned.collect();
        let is_only_boot = options.suites == [Suite::Boot];
        let has_boot = options.suites.contains(&Suite::Boot) && !is_only_boot;
        if chosen.is_none() && has_boot && !plan.iter().any(|planned| planned.status.is_ready()) {
            let noun = self.noun();
            let why = format!("no runtime is ready on this {noun} (run `kinhin doctor`)");
            return Err(BenchError::NothingToRun(why));
        }
        Ok(plan)
    }

    /// Refuses a run that would fill the disk.
    pub(super) fn check_disk(&self, options: &BenchmarkOptions, plan: &[Planned]) -> Result<(), BenchError> {
        // Swift counts VMs that cannot run too, which outside of a Mac are all of them.
        let is_vm = |planned: &Planned| planned.runtime == RuntimeId::Tart && planned.status.is_ready();
        let has_vms = plan.iter().any(is_vm);
        let usual = if has_vms { VM_DISK } else { CONTAINER_DISK };
        let mut needed = self.config.guest.disk_gb.unwrap_or(usual) + 1;
        if options.suites.contains(&Suite::Large) {
            needed += i64::from(Profile::of(options).blob_mb / 1024) + 1;
        }
        let free = i64::from(self.guests.resources().free_disk_gb);
        if free < needed {
            return Err(BenchError::InsufficientDisk { needed, free });
        }
        Ok(())
    }
}

fn only(chosen: &[RuntimeId], is_wanted: impl Fn(&RuntimeId) -> bool) -> Vec<RuntimeId> {
    chosen.iter().copied().filter(is_wanted).collect()
}
