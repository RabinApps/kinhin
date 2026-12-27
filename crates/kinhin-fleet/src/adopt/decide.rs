//! How a recovered instance goes on. `resumeAdopted` in `FleetAdoption.swift`, without its waits.
//!
//! Registering a runner again replaces the one with its name, which would end the job of a busy one. So an instance is
//! registered only when its forge says that nothing is lost by it, and held while the forge says nothing.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{Forge, ForgeRunner, VmPhase, VmRecord, counted};

use crate::isolation::is_strict;
use crate::lifecycle::Entry;
use crate::parts::Timings;
use crate::refusals::Refusals;
use crate::settings::{Settings, Systems};

/// What a forge knows about its runners.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct Listing {
    /// Its runner list.
    pub(super) runners: Vec<ForgeRunner>,
    /// The number of jobs that run, on a forge without a runner list.
    pub(super) running: Option<usize>,
}

/// What is known about one recovered instance.
pub(super) struct Finding<'a> {
    pub(super) record: &'a VmRecord,
    /// The account it is for.
    pub(super) account: &'a str,
    /// Its runners.
    pub(super) names: Vec<String>,
    pub(super) settings: &'a Settings,
    pub(super) refusals: &'a Refusals,
    /// The systems in the VMs.
    pub(super) systems: &'a Systems,
    pub(super) timings: &'a Timings,
    /// The forge of its account; `None` while that is not attached.
    pub(super) forge: Option<&'a Arc<dyn Forge>>,
    /// `None` when the forge did not answer, or was not asked.
    pub(super) listing: Option<&'a Listing>,
    /// How long it has been held.
    pub(super) held: Duration,
}

/// What to do with it.
pub(super) enum Decision {
    /// Ask again in the next pass.
    Hold,
    /// Remove it, for this reason.
    Delete(String),
    /// Go on with its lifecycle.
    Drive {
        /// The forge of its account.
        forge: Arc<dyn Forge>,
        /// Where to go on.
        entry: Entry,
        /// Its phase until then.
        phase: VmPhase,
    },
}

/// Whether the forge has to say how `record`'s instance goes on. One whose runner was registered is only watched again.
/// One that waited for a job has none, or the last engine ended after it claimed one.
pub(super) fn needs_listing(record: &VmRecord) -> bool {
    !matches!(record.phase, VmPhase::Ready | VmPhase::Busy) || record.awaiting_job == Some(true)
}

pub(super) fn decide(finding: &Finding<'_>) -> Decision {
    let account = finding.account;
    if finding.settings.account(account).is_none() {
        return Decision::Delete(format!("account {account} is no longer configured"));
    }
    let Some(forge) = finding.forge else {
        return finding.without_forge(account);
    };
    let phase = finding.record.phase;
    if !needs_listing(finding.record) {
        return drive(forge, Entry::Registered, phase);
    }
    if forge.pushed_runs().is_some() {
        // Its job went back when the connection of the last engine broke, unless its runner may have started.
        return if phase == VmPhase::Registering {
            drive(forge, Entry::Registered, VmPhase::Busy)
        } else {
            Decision::Delete("its job went back to Kinhin Relay".to_owned())
        };
    }
    let Some(listing) = finding.listing else {
        return Decision::Hold;
    };
    let is_running = listing.running.map(|jobs| jobs > 0);
    let found: Vec<_> = listing
        .runners
        .iter()
        .filter(|runner| finding.names.contains(&runner.name))
        .collect();
    let is_busy = is_running.unwrap_or_else(|| found.iter().any(|runner| runner.busy));
    let is_whole = is_running.is_none() && found.len() >= finding.names.len();
    if is_busy || is_whole {
        let phase = if is_busy { VmPhase::Busy } else { VmPhase::Ready };
        return drive(forge, Entry::Registered, phase);
    }
    finding.register(forge, found.len())
}

impl Finding<'_> {
    /// A broken token must not hold a place for ever. An instance that may be at work gets as long as a job may take.
    fn without_forge(&self, account: &str) -> Decision {
        let limit = if needs_listing(self.record) {
            self.timings.hold
        } else {
            self.timings.longest_job()
        };
        if self.held < limit {
            return Decision::Hold;
        }
        let minutes = counted(limit.as_secs() / 60, "minute", "minutes");
        Decision::Delete(format!("no {account} forge attached for {minutes}"))
    }

    /// No runner of it works, and some are missing: registers all of them. A strict instance is not used again when it
    /// may have run its job.
    fn register(&self, forge: &Arc<dyn Forge>, found: usize) -> Decision {
        if is_strict(self.record) && found > 0 {
            let all = self.names.len();
            return Decision::Delete(format!(
                "{found} of {all} runners left; the others may have run a job already"
            ));
        }
        if is_strict(self.record) && self.record.phase == VmPhase::Registering {
            return Decision::Delete("its runner may have run a job already".to_owned());
        }
        if let Some(reason) = self.settings.misfit(self.record, self.refusals, self.systems) {
            return Decision::Delete(reason.to_owned());
        }
        drive(forge, Entry::Found, VmPhase::Booting)
    }
}

fn drive(forge: &Arc<dyn Forge>, entry: Entry, phase: VmPhase) -> Decision {
    Decision::Drive {
        forge: Arc::clone(forge),
        entry,
        phase,
    }
}

#[cfg(test)]
mod tests;
