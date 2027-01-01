//! `placement:`: a job that asks for a general name (`kinhin`, `kinhin-linux`, `kinhin-large`) runs wherever there is
//! room. Ported from `Placement.swift`.
//!
//! A forge hands a job to any runner with its labels, so a target registers a name only when it can serve every job that
//! asks for it.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId;

use crate::scale::IdleKey;

/// The name that every target has.
const BASE: &str = "kinhin";

/// What a guest runs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GuestOs {
    /// macOS.
    MacOs,
    /// Linux.
    Linux,
}

impl GuestOs {
    const fn name(self) -> &'static str {
        match self {
            Self::MacOs => "macos",
            Self::Linux => "linux",
        }
    }
}

/// The least a target has for the names of a size.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Size {
    /// CPUs. 0 for any.
    pub cpus: i64,
    /// Memory in GB. 0 for any.
    pub memory_gb: i64,
    /// Disk in GB, or `None` for any.
    pub disk_gb: Option<i64>,
}

/// The sizes by name.
pub type Sizes = BTreeMap<String, Size>;

/// A place where an instance can start.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Target {
    /// What the plan counts it by.
    pub key: IdleKey,
    /// What its guests run.
    pub os: GuestOs,
    /// The CPUs of one instance.
    pub cpus: i64,
    /// Its memory in GB.
    pub memory_gb: i64,
    /// Its disk in GB. `None` when that is not known, which is enough for no size with a disk.
    pub disk_gb: Option<i64>,
    /// What its runners register with, besides the general names. A job that asks for all of these lands here.
    pub labels: Vec<String>,
}

impl Target {
    fn meets(&self, size: &Size) -> bool {
        let has_disk = size.disk_gb.is_none_or(|disk| self.disk_gb.unwrap_or(0) >= disk);
        self.cpus >= size.cpus && self.memory_gb >= size.memory_gb && has_disk
    }

    /// The general names that its runners register with.
    #[must_use]
    pub fn names(&self, sizes: &Sizes) -> Vec<String> {
        let of_os = format!("{BASE}-{}", self.os.name());
        let met = sizes.iter().filter(|(_, size)| self.meets(size));
        let more: Vec<_> = met
            .flat_map(|(size, _)| [format!("{BASE}-{size}"), format!("{of_os}-{size}")])
            .collect();
        [BASE.to_owned(), of_os].into_iter().chain(more).collect()
    }

    /// Containers before VMs, so that the two VMs of macOS stay free, and small before large, so that the large stay free.
    fn rank(&self) -> (i64, i64, i64, &IdleKey) {
        let runtime = match (self.key.on(), self.os) {
            (RuntimeId::AppleContainer, _) => 0,
            (RuntimeId::Docker, _) => 1,
            (_, GuestOs::Linux) => 2,
            (_, GuestOs::MacOs) => 3,
        };
        (runtime, self.cpus, self.memory_gb, &self.key)
    }
}

/// Every general name that `sizes` can produce, whether a target has it or not.
#[must_use]
pub fn all_names(sizes: &Sizes) -> BTreeSet<String> {
    let oses = [GuestOs::MacOs, GuestOs::Linux].map(|os| format!("{BASE}-{}", os.name()));
    let with_sizes = |prefix: String| {
        let more: Vec<_> = sizes.keys().map(|size| format!("{prefix}-{size}")).collect();
        [prefix].into_iter().chain(more)
    };
    let prefixes = [BASE.to_owned()].into_iter().chain(oses);
    prefixes.flat_map(with_sizes).collect()
}

/// Where a job goes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Placed<'a> {
    /// It asks for no general name: its labels say where, as without `placement:`.
    AsLabeled,
    /// To this target, which may be full.
    On(&'a Target),
    /// No target can serve it.
    Nowhere,
}

/// Finds a target for each job.
#[derive(Clone, Debug)]
pub struct Placement<'a> {
    /// The first is the one to try first.
    targets: Vec<&'a Target>,
    sizes: &'a Sizes,
    names: BTreeSet<String>,
}

impl<'a> Placement<'a> {
    /// Places jobs on `targets`, each of which could start an instance now if it had the room.
    #[must_use]
    pub fn new(targets: impl IntoIterator<Item = &'a Target>, sizes: &'a Sizes) -> Self {
        let mut targets: Vec<_> = targets.into_iter().collect();
        targets.sort_by(|one, other| one.rank().cmp(&other.rank()));
        Self {
            targets,
            sizes,
            names: all_names(sizes),
        }
    }

    /// Whether a job with the labels `asked` asks for a general name.
    #[must_use]
    pub fn is_general(&self, asked: &[String]) -> bool {
        asked.iter().any(|label| self.names.contains(&label.to_lowercase()))
    }

    /// Where a job with the labels `asked` goes. `claim` takes a job slot of a target, and is false when it has none. When
    /// all are full that is the target to try first: there it counts as demand, and the next pass places it again.
    ///
    /// `can_serve` says whether a target can ever give the job the size that it asks for. When none can, it still goes to
    /// one, where the queue says why it does not run.
    pub fn place(
        &self,
        asked: &[String],
        can_serve: impl Fn(&Target) -> bool,
        claim: impl FnMut(&&'a Target) -> bool,
    ) -> Placed<'a> {
        let asked: BTreeSet<_> = asked.iter().map(|label| label.to_lowercase()).collect();
        // The others (`self-hosted`, an architecture, a tool) have to be on the runners too.
        let (general, others): (BTreeSet<_>, BTreeSet<_>) =
            asked.into_iter().partition(|label| self.names.contains(label));
        if general.is_empty() {
            return Placed::AsLabeled;
        }
        let serves = |target: &&&'a Target| {
            let names: BTreeSet<_> = target.names(self.sizes).into_iter().collect();
            let labels: BTreeSet<_> = target.labels.iter().map(|label| label.to_lowercase()).collect();
            general.is_subset(&names) && others.is_subset(&labels)
        };
        let named: Vec<_> = self.targets.iter().filter(serves).copied().collect();
        let has_size = named.iter().any(|target| can_serve(target));
        let mut able = named.into_iter().filter(|target| !has_size || can_serve(target));
        let Some(first) = able.clone().next() else {
            return Placed::Nowhere;
        };
        Placed::On(able.find(claim).unwrap_or(first))
    }
}

#[cfg(test)]
mod tests;
