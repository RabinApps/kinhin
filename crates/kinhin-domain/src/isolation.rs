//! How hard a job is walled off from the host and from other jobs.

raw_enum! {
    /// How hard a job is walled off (`isolation:` at the fleet, project or route level).
    pub enum IsolationMode {
        /// The safe tier for code you do not trust.
        Strict = "strict",
        /// Several runners may share a guest.
        Shared = "shared",
        /// The explicit opt-out, `none` in YAML.
        Off = "none",
    }
}

raw_enum! {
    /// Who wrote the code a job runs: the input to the implicit isolation default.
    pub enum JobOrigin {
        /// Same-repo code the forge vouches for.
        Trusted = "trusted",
        /// A pull or merge request from a fork.
        Fork = "fork",
        /// The forge did not say where the code came from (treated like a fork).
        Unknown = "unknown",
    }
}

raw_enum! {
    /// What a runner may do with the host toolchain cache.
    pub enum CacheAccess {
        /// Not mounted at all.
        Off = "off",
        /// The shared cache is a read-only seed: the runner gets a private copy-on-write clone of it.
        Seeded = "seeded",
        /// The shared cache itself, writable (only with `isolation: none`).
        Writable = "writable",
    }
}

impl JobOrigin {
    /// The origin a job's fork flags stand for (the same rule as [`ForgeJob::is_untrusted`](crate::ForgeJob)).
    #[must_use]
    pub const fn from_fork_flags(is_fork: bool, fork_known: bool) -> Self {
        match (is_fork, fork_known) {
            (true, _) => Self::Fork,
            (false, true) => Self::Trusted,
            (false, false) => Self::Unknown,
        }
    }
}

/// The constraints one isolation mode puts on a runner. A policy states limits, not settings: `max_runners_per_vm` is a
/// cap, `requires_softnet` means "required", and the configured values apply wherever the policy says nothing.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[expect(
    clippy::struct_excessive_bools,
    reason = "each is an independent limit, named as in Swift"
)]
pub struct IsolationPolicy {
    /// The mode in force (the implicit default included).
    pub mode: IsolationMode,
    /// True when a config key chose the mode; false when it came from the job's origin.
    pub explicit: bool,
    /// Who wrote the job's code.
    pub origin: JobOrigin,
    /// The most runner processes one guest may serve; `None` = whatever `runners_per_vm` says.
    pub max_runners_per_vm: Option<i64>,
    /// Tart VMs must boot with `--net-softnet` whatever `tart_softnet` says.
    pub requires_softnet: bool,
    /// What the runner may do with the toolchain cache, when its project asks for one.
    pub cache: CacheAccess,
    /// The guest's runner user may use passwordless `sudo`.
    pub runner_user_sudo: bool,
    /// The guest's runner user may join the `docker` group.
    pub docker_group: bool,
    /// Linux containers drop capabilities, run non-root and read-only where the image allows.
    pub harden_containers: bool,
}

/// What a route gets when nobody resolved a policy: trusted code, `shared` behaviour.
impl Default for IsolationPolicy {
    fn default() -> Self {
        Self::new(IsolationMode::Shared, false, JobOrigin::Trusted)
    }
}

impl IsolationPolicy {
    /// The policy for `mode`; `explicit` says whether the user chose it. A `strict` guest hosts one runner.
    #[must_use]
    pub const fn new(mode: IsolationMode, explicit: bool, origin: JobOrigin) -> Self {
        let is_strict = matches!(mode, IsolationMode::Strict);
        Self {
            mode,
            explicit,
            origin,
            max_runners_per_vm: if is_strict { Some(1) } else { None },
            requires_softnet: is_strict,
            cache: match mode {
                IsolationMode::Strict => CacheAccess::Off,
                IsolationMode::Shared => CacheAccess::Seeded,
                IsolationMode::Off => CacheAccess::Writable,
            },
            runner_user_sudo: !is_strict,
            docker_group: !is_strict,
            harden_containers: is_strict,
        }
    }

    /// Picks the policy for a job: an explicit mode wins (route, then project, then fleet); without one, fork PRs and
    /// jobs of unknown origin get `strict` and trusted jobs get `shared`.
    #[must_use]
    pub fn resolve(explicit: Option<IsolationMode>, origin: JobOrigin) -> Self {
        let implicit = match origin {
            JobOrigin::Trusted => IsolationMode::Shared,
            JobOrigin::Fork | JobOrigin::Unknown => IsolationMode::Strict,
        };
        Self::new(explicit.unwrap_or(implicit), explicit.is_some(), origin)
    }

    /// This policy where a `strict` guest hosts `runners` runners as separate guest users, instead of one. It plays no
    /// part in the other modes.
    #[must_use]
    pub fn with_strict_runners_per_vm(self, runners: i64) -> Self {
        Self {
            max_runners_per_vm: self.max_runners_per_vm.map(|_| runners.max(1)),
            ..self
        }
    }

    /// This policy for an instance that already boots behind Softnet: booting it again keeps it there.
    #[must_use]
    pub const fn requiring_softnet(self) -> Self {
        Self {
            requires_softnet: true,
            ..self
        }
    }

    /// The runners one guest hosts: the configured figure, except that `strict` allows only as many as it was made with.
    #[must_use]
    pub fn effective_runners_per_vm(&self, configured: i64) -> i64 {
        match self.mode {
            IsolationMode::Strict => configured.min(self.max_runners_per_vm.unwrap_or(1)).max(1),
            IsolationMode::Shared | IsolationMode::Off => configured,
        }
    }

    /// Whether this policy puts several runners, each its own guest user, in one `strict` guest.
    #[must_use]
    pub fn shares_strict_guest(&self) -> bool {
        self.mode == IsolationMode::Strict && self.max_runners_per_vm.unwrap_or(1) > 1
    }

    /// Whether VMs must boot behind Softnet, given the fleet's `tart_softnet`.
    #[must_use]
    pub fn effective_softnet(&self, configured: Option<bool>) -> bool {
        self.requires_softnet || configured == Some(true)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn explicit(mode: IsolationMode) -> IsolationPolicy {
        IsolationPolicy::new(mode, true, JobOrigin::Trusted)
    }

    // IsolationPolicyTests

    #[test]
    fn strict_forces_the_tightest_settings() {
        let policy = explicit(IsolationMode::Strict);
        assert_eq!(policy.max_runners_per_vm, Some(1));
        assert!(policy.requires_softnet);
        assert_eq!(policy.cache, CacheAccess::Off);
        assert!(!policy.runner_user_sudo);
        assert!(!policy.docker_group);
        assert!(policy.harden_containers);
        assert_eq!(policy.effective_runners_per_vm(4), 1);
        assert!(policy.effective_softnet(None));
        assert!(policy.effective_softnet(Some(false)));
    }

    #[test]
    fn strict_hosts_as_many_runners_as_it_is_told_and_stays_strict_otherwise() {
        let policy = explicit(IsolationMode::Strict).with_strict_runners_per_vm(3);
        assert_eq!(policy.max_runners_per_vm, Some(3));
        assert_eq!(policy.effective_runners_per_vm(3), 3);
        assert_eq!(
            policy.effective_runners_per_vm(1),
            1,
            "what it was made with is a cap, not a count"
        );
        assert_eq!(policy.effective_runners_per_vm(5), 3);
        assert!(policy.shares_strict_guest());
        assert_eq!(
            policy.with_strict_runners_per_vm(0),
            explicit(IsolationMode::Strict),
            "nothing but the count changes, and it is at least one"
        );
        assert!(!explicit(IsolationMode::Strict).shares_strict_guest());
        let shared = explicit(IsolationMode::Shared).with_strict_runners_per_vm(3);
        assert!(!shared.shares_strict_guest());
        assert_eq!(shared.effective_runners_per_vm(2), 2);
    }

    #[test]
    fn shared_keeps_todays_behaviour_with_a_seeded_cache() {
        let policy = explicit(IsolationMode::Shared);
        assert_eq!(policy.max_runners_per_vm, None);
        assert!(!policy.requires_softnet);
        assert_eq!(policy.cache, CacheAccess::Seeded);
        assert!(policy.runner_user_sudo);
        assert!(policy.docker_group);
        assert!(!policy.harden_containers);
        assert_eq!(policy.effective_runners_per_vm(4), 4);
        assert!(!policy.effective_softnet(None));
        assert!(
            policy.effective_softnet(Some(true)),
            "the configured tart_softnet still applies"
        );
    }

    #[test]
    fn none_is_the_only_mode_with_a_writable_shared_cache() {
        assert_eq!(explicit(IsolationMode::Off).cache, CacheAccess::Writable);
        let standard = IsolationPolicy::default();
        assert_eq!((standard.mode, standard.explicit), (IsolationMode::Shared, false));
        assert_eq!(standard.origin, JobOrigin::Trusted);
    }

    #[test]
    fn effective_runners_per_vm_is_at_least_one_under_strict() {
        let policy = explicit(IsolationMode::Strict);
        assert_eq!(policy.effective_runners_per_vm(1), 1);
        assert_eq!(policy.effective_runners_per_vm(0), 1);
    }

    #[test]
    fn requiring_softnet_changes_nothing_else() {
        let shared = explicit(IsolationMode::Shared);
        assert_eq!(
            shared.requiring_softnet(),
            IsolationPolicy {
                requires_softnet: true,
                ..shared
            }
        );
    }

    #[test]
    fn job_origin_mirrors_the_forge_job_rule() {
        assert_eq!(JobOrigin::from_fork_flags(true, true), JobOrigin::Fork);
        assert_eq!(JobOrigin::from_fork_flags(true, false), JobOrigin::Fork);
        assert_eq!(JobOrigin::from_fork_flags(false, false), JobOrigin::Unknown);
        assert_eq!(JobOrigin::from_fork_flags(false, true), JobOrigin::Trusted);
    }

    #[test]
    fn unconfigured_jobs_are_strict_unless_trusted() {
        for (origin, mode) in [
            (JobOrigin::Fork, IsolationMode::Strict),
            (JobOrigin::Unknown, IsolationMode::Strict),
            (JobOrigin::Trusted, IsolationMode::Shared),
        ] {
            assert_eq!(
                IsolationPolicy::resolve(None, origin),
                IsolationPolicy::new(mode, false, origin)
            );
        }
    }

    #[test]
    fn an_explicit_mode_beats_the_origin() {
        let relaxed = IsolationPolicy::resolve(Some(IsolationMode::Shared), JobOrigin::Fork);
        assert_eq!(
            relaxed,
            IsolationPolicy::new(IsolationMode::Shared, true, JobOrigin::Fork)
        );
        let strict = IsolationPolicy::resolve(Some(IsolationMode::Strict), JobOrigin::Trusted);
        assert_eq!(strict.mode, IsolationMode::Strict);
    }
}
