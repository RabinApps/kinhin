//! Which steps `isolation: strict` serves with a runner that stays outside the guest. `StepPairings.swift` and the pure
//! part of `StepEnvironment.swift`.
//!
//! Bitbucket's runner credential is good for more than one job, so no guest may hold it: the runner stays on the host, and
//! each step gets a fresh guest. A pairing of a runner with a kind of guest is built before it is trusted. Until a live run
//! against the forge has passed, the fleet refuses it, and the process that looks after the runner ends a step that would
//! use it.

use crate::{BuildKind, ForgeId, HostOs, RuntimeId};

raw_enum! {
    /// What turns the requests of a forge's runner into guests.
    pub enum StepFrontEnd {
        /// Atlassian's Bitbucket runner in its `macos-tart` mode.
        AtlassianTart = "atlassian-tart",
    }
}

impl StepFrontEnd {
    /// The one that keeps the runner of `forge`, and its credential, outside the guest; `None` for a forge whose runner
    /// takes one job and can sit in the guest.
    #[must_use]
    pub fn of(forge: ForgeId) -> Option<Self> {
        (forge == ForgeId::Bitbucket).then_some(Self::AtlassianTart)
    }
}

raw_enum! {
    /// The throwaway place that a step runs in.
    pub enum StepEnvironmentKind {
        /// A Tart VM.
        TartVm = "tart-vm",
        /// An Apple container, with a kernel of its own.
        AppleContainer = "apple-container",
        /// A hardened Docker container on a Linux host, which shares that host's kernel.
        Docker = "docker",
    }
}

raw_enum! {
    /// What a guest runs.
    pub enum StepSystem {
        /// macOS.
        MacOs = "macOS",
        /// Linux.
        Linux = "linux",
    }
}

impl StepSystem {
    /// From what a guest prints for `uname -s`.
    #[must_use]
    pub fn from_uname(uname: &str) -> Option<Self> {
        match uname.trim() {
            "Darwin" => Some(Self::MacOs),
            "Linux" => Some(Self::Linux),
            _ => None,
        }
    }

    const fn display_name(self) -> &'static str {
        match self {
            Self::MacOs => "macOS",
            Self::Linux => "Linux",
        }
    }
}

impl StepEnvironmentKind {
    /// The runtime whose budget it counts against.
    #[must_use]
    pub const fn runtime(self) -> RuntimeId {
        match self {
            Self::TartVm => RuntimeId::Tart,
            Self::AppleContainer => RuntimeId::AppleContainer,
            Self::Docker => RuntimeId::Docker,
        }
    }

    /// The disk that the fleet plans with where the config names none, in GB.
    #[must_use]
    pub const fn planned_disk_gb(self) -> u32 {
        match self {
            Self::TartVm => 50,
            Self::AppleContainer | Self::Docker => 8,
        }
    }

    /// The systems that its guests can run.
    #[must_use]
    pub const fn systems(self) -> &'static [StepSystem] {
        match self {
            Self::TartVm => &[StepSystem::MacOs, StepSystem::Linux],
            Self::AppleContainer | Self::Docker => &[StepSystem::Linux],
        }
    }

    /// What people call it.
    #[must_use]
    pub const fn display_name(self) -> &'static str {
        match self {
            Self::TartVm => "Tart VM",
            Self::AppleContainer => "Apple container",
            Self::Docker => "Docker container",
        }
    }
}

/// One front end with one kind of guest and one system: what kinhin tries live, and so what `strict` serves or refuses.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct StepPairing {
    /// Whose runner.
    pub front_end: StepFrontEnd,
    /// The kind of guest.
    pub environment: StepEnvironmentKind,
    /// What it runs.
    pub system: StepSystem,
}

impl StepPairing {
    /// Bitbucket's runner with steps in macOS Tart VMs.
    pub const BITBUCKET_MACOS_TART: Self = Self::bitbucket(StepEnvironmentKind::TartVm, StepSystem::MacOs);
    /// With steps in Linux Tart VMs.
    pub const BITBUCKET_LINUX_TART: Self = Self::bitbucket(StepEnvironmentKind::TartVm, StepSystem::Linux);
    /// With steps in Apple containers.
    pub const BITBUCKET_APPLE_CONTAINER: Self = Self::bitbucket(StepEnvironmentKind::AppleContainer, StepSystem::Linux);
    /// With steps in Docker containers on a Linux host.
    pub const BITBUCKET_DOCKER: Self = Self::bitbucket(StepEnvironmentKind::Docker, StepSystem::Linux);

    const fn bitbucket(environment: StepEnvironmentKind, system: StepSystem) -> Self {
        Self {
            front_end: StepFrontEnd::AtlassianTart,
            environment,
            system,
        }
    }
}

/// The pairings that `strict` serves in this process.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StepPairings(Vec<StepPairing>);

/// Those alone, for a test of what `strict` does without the others.
impl FromIterator<StepPairing> for StepPairings {
    fn from_iter<T: IntoIterator<Item = StepPairing>>(pairings: T) -> Self {
        Self(pairings.into_iter().collect())
    }
}

impl StepPairings {
    /// The pairings that have passed a live run. Add one only after that run, and say so in docs/isolation.md and on the
    /// page of the forge.
    pub const LIVE_TESTED: [StepPairing; 3] = [
        StepPairing::BITBUCKET_MACOS_TART,
        StepPairing::BITBUCKET_LINUX_TART,
        StepPairing::BITBUCKET_APPLE_CONTAINER,
    ];

    /// Built, and waiting for a live run. For that run a debug build serves one when its variable is 1. A release build
    /// ignores the variables.
    pub const TRIALS: [(StepPairing, &str); 1] = [(StepPairing::BITBUCKET_DOCKER, "KINHIN_TRIAL_BITBUCKET_DOCKER")];

    /// What a `build` serves when `variable` gives the variables of this process.
    #[must_use]
    pub fn served(build: BuildKind, variable: impl Fn(&str) -> Option<String>) -> Self {
        let is_on = |name: &str| build == BuildKind::Debug && variable(name).as_deref() == Some("1");
        let trials = Self::TRIALS.into_iter().filter(|(_, name)| is_on(name));
        let served = Self::LIVE_TESTED.into_iter();
        served.chain(trials.map(|(pairing, _)| pairing)).collect()
    }

    /// Whether `strict` serves `pairing`.
    #[must_use]
    pub fn serves(&self, pairing: StepPairing) -> bool {
        self.0.contains(&pairing)
    }

    /// Whether an account of `forge` can have its steps on `runtime` of a host with `os`. Docker on macOS and Windows never
    /// serves one: its containers share one VM.
    #[must_use]
    pub fn serves_on(&self, forge: ForgeId, runtime: RuntimeId, os: HostOs) -> bool {
        let front_end = StepFrontEnd::of(forge);
        let is_apart = runtime != RuntimeId::Docker || os == HostOs::Linux;
        let mut pairings = self.0.iter();
        is_apart
            && pairings.any(|pairing| Some(pairing.front_end) == front_end && pairing.environment.runtime() == runtime)
    }

    /// Where `strict` serves the steps of `front_end` on a host with `os`: "Tart VMs or Apple containers", or `one` of
    /// them, "a Tart VM or an Apple container".
    #[must_use]
    pub fn places(&self, front_end: StepFrontEnd, os: HostOs, one: bool) -> String {
        let kinds = StepEnvironmentKind::ALL.iter().copied();
        let kinds = kinds.filter(|kind| *kind != StepEnvironmentKind::Docker || os == HostOs::Linux);
        let mut places: Vec<_> = kinds.filter_map(|kind| self.place(front_end, kind, one)).collect();
        let last = places.pop().unwrap_or_default();
        if places.is_empty() {
            last
        } else {
            format!("{} or {last}", places.join(", "))
        }
    }

    fn place(&self, front_end: StepFrontEnd, environment: StepEnvironmentKind, one: bool) -> Option<String> {
        let all = environment.systems().iter().copied();
        let is_served = |system: &StepSystem| {
            self.serves(StepPairing {
                front_end,
                environment,
                system: *system,
            })
        };
        let served: Vec<_> = all.filter(is_served).collect();
        let name = environment.display_name();
        let place = match served.as_slice() {
            [] => return None,
            [system] if environment.systems().len() > 1 => format!("{} {name}", system.display_name()),
            _ => name.to_owned(),
        };
        let article = if place.starts_with('A') { "an" } else { "a" };
        Some(if one {
            format!("{article} {place}")
        } else {
            format!("{place}s")
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn served(build: BuildKind, value: Option<&str>) -> StepPairings {
        StepPairings::served(build, |name| {
            assert_eq!(name, "KINHIN_TRIAL_BITBUCKET_DOCKER");
            value.map(str::to_owned)
        })
    }

    #[test]
    fn a_pairing_of_bitbucket_is_the_one_of_its_guest() {
        let pairing = StepPairing::bitbucket(StepEnvironmentKind::Docker, StepSystem::Linux);
        assert_eq!(pairing, StepPairing::BITBUCKET_DOCKER);
    }

    /// `StepPairingsTests`: Docker waits for its live run, in every release build.
    #[test]
    fn docker_is_served_only_in_a_trial_of_a_debug_build() {
        let docker = StepPairing::BITBUCKET_DOCKER;
        for (build, value, is_served) in [
            (BuildKind::Release, None, false),
            (BuildKind::Release, Some("1"), false),
            (BuildKind::Debug, None, false),
            (BuildKind::Debug, Some("true"), false),
            (BuildKind::Debug, Some("1"), true),
        ] {
            let pairings = served(build, value);
            assert_eq!(pairings.serves(docker), is_served);
            assert_eq!(
                pairings.serves_on(ForgeId::Bitbucket, RuntimeId::Docker, HostOs::Linux),
                is_served
            );
            for os in [HostOs::MacOs, HostOs::Windows] {
                assert!(!pairings.serves_on(ForgeId::Bitbucket, RuntimeId::Docker, os));
            }
            assert!(
                StepPairings::LIVE_TESTED
                    .into_iter()
                    .all(|pairing| pairings.serves(pairing))
            );
            assert!(pairings.serves_on(ForgeId::Bitbucket, RuntimeId::Tart, HostOs::MacOs));
            assert!(!pairings.serves_on(ForgeId::Bitbucket, RuntimeId::Host, HostOs::Linux));
            assert!(!pairings.serves_on(ForgeId::Gitea, RuntimeId::Tart, HostOs::MacOs));
        }
    }

    // OutsideRunnersConfigTests, for the words of a refusal.
    #[test]
    fn the_places_are_named_as_in_swift() {
        let front_end = StepFrontEnd::AtlassianTart;
        let (now, trial) = (served(BuildKind::Release, None), served(BuildKind::Debug, Some("1")));
        assert_eq!(
            now.places(front_end, HostOs::Linux, false),
            "Tart VMs or Apple containers"
        );
        assert_eq!(
            now.places(front_end, HostOs::Linux, true),
            "a Tart VM or an Apple container"
        );
        assert_eq!(
            trial.places(front_end, HostOs::Linux, false),
            "Tart VMs, Apple containers or Docker containers"
        );
        assert_eq!(
            trial.places(front_end, HostOs::MacOs, false),
            "Tart VMs or Apple containers"
        );
        let mac = StepPairings(vec![StepPairing::BITBUCKET_MACOS_TART]);
        assert_eq!(mac.places(front_end, HostOs::MacOs, true), "a macOS Tart VM");
        let linux = StepPairings(vec![StepPairing::BITBUCKET_LINUX_TART]);
        assert_eq!(linux.places(front_end, HostOs::MacOs, false), "Linux Tart VMs");
        assert_eq!(StepPairings(Vec::new()).places(front_end, HostOs::MacOs, true), "");
    }

    #[test]
    fn a_kind_counts_against_its_runtime() {
        let facts = StepEnvironmentKind::ALL.iter();
        let facts: Vec<_> = facts
            .map(|kind| (kind.as_str(), kind.runtime(), kind.planned_disk_gb()))
            .collect();
        assert_eq!(
            facts,
            [
                ("tart-vm", RuntimeId::Tart, 50),
                ("apple-container", RuntimeId::AppleContainer, 8),
                ("docker", RuntimeId::Docker, 8),
            ]
        );
    }

    #[test]
    fn a_guest_says_what_it_runs() {
        let systems = ["Linux\n", " Darwin ", "FreeBSD", ""].map(StepSystem::from_uname);
        assert_eq!(systems, [Some(StepSystem::Linux), Some(StepSystem::MacOs), None, None]);
    }
}
