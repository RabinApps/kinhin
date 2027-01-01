//! What a runtime needs to know to build a runner for one repository.

use std::time::Duration;

use crate::{CacheAccess, IsolationPolicy, ToolchainsConfig};

/// The routing context a runtime needs to provision and register a runner for one repo: the fleet's config values, or
/// the per-project image a record was bound to.
#[derive(Clone, Debug, PartialEq, Eq)]
#[expect(
    clippy::struct_excessive_bools,
    reason = "each is an independent setting, named as in Swift"
)]
pub struct RepoRoute {
    /// The repository or organization served.
    pub repo: String,
    /// The image instances start from.
    pub image: String,
    /// Whether a runner takes one job.
    pub ephemeral: bool,
    /// How long an instance may take to boot.
    pub boot_timeout: Duration,
    /// Opt-in per project (`projects[].share_cache`): share the host toolchain cache into this route's runners, so
    /// per-job installs hit a warm cache. Best-effort.
    pub cache_mount: bool,
    /// The toolchains baked into `image`; `None` = none baked.
    pub toolchains: Option<ToolchainsConfig>,
    /// The project image key scoping the cache share; `None` = the whole cache.
    pub cache_scope: Option<String>,
    /// `runner_user_sudo`: in a guest with several runners, each runner user gets passwordless sudo.
    pub runner_user_sudo: bool,
    /// `runner_sandbox`, never under `strict` (one job per instance there).
    pub runner_sandbox: bool,
    /// How isolated this route's runners must be (`isolation:` resolved for the job's origin).
    pub isolation: IsolationPolicy,
    /// Its runner stays on the host and gets a fresh VM per step.
    pub outside_runner: bool,
    /// The named Apple container pool that the instance belongs to; `None` for the default one.
    pub container_pool: Option<String>,
    /// The size its job asked for; `None` for the configured one of the runtime.
    pub size: Option<InstanceSize>,
}

/// The CPUs and memory of one instance.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InstanceSize {
    /// The CPUs.
    pub cpus: u32,
    /// The memory in GB.
    pub memory_gb: u32,
}

impl RepoRoute {
    /// A route with every opt-in off and the default isolation.
    #[must_use]
    pub fn new(repo: impl Into<String>, image: impl Into<String>, ephemeral: bool, boot_timeout: Duration) -> Self {
        Self {
            repo: repo.into(),
            image: image.into(),
            ephemeral,
            boot_timeout,
            cache_mount: false,
            toolchains: None,
            cache_scope: None,
            runner_user_sudo: false,
            runner_sandbox: false,
            isolation: IsolationPolicy::default(),
            outside_runner: false,
            container_pool: None,
            size: None,
        }
    }

    /// The size of the instance, or `cpus` and `memory_gb` when its job asked for none.
    #[must_use]
    pub fn size_or(&self, cpus: u32, memory_gb: u32) -> InstanceSize {
        self.size.unwrap_or(InstanceSize { cpus, memory_gb })
    }

    /// What the runner gets of the toolchain cache: nothing unless `cache_mount` asks and the policy allows.
    #[must_use]
    pub const fn cache_access(&self) -> CacheAccess {
        if self.cache_mount {
            self.isolation.cache
        } else {
            CacheAccess::Off
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{IsolationMode, JobOrigin};

    #[test]
    fn a_size_that_a_job_asked_for_replaces_the_configured_one() {
        let mut route = RepoRoute::new("acme/web", "tahoe-base", true, Duration::from_mins(5));
        let size = |cpus, memory_gb| InstanceSize { cpus, memory_gb };
        assert_eq!(route.size_or(2, 4), size(2, 4));
        route.size = Some(size(8, 16));
        assert_eq!(route.size_or(2, 4), size(8, 16));
    }

    #[test]
    fn the_cache_needs_both_the_project_and_the_policy() {
        let plain = RepoRoute::new("acme/web", "tahoe-base", true, Duration::from_mins(5));
        assert_eq!(plain.cache_access(), CacheAccess::Off);
        let mounted = RepoRoute {
            cache_mount: true,
            ..plain
        };
        assert_eq!(mounted.cache_access(), CacheAccess::Seeded);
        let strict = IsolationPolicy::new(IsolationMode::Strict, true, JobOrigin::Trusted);
        assert_eq!(
            RepoRoute {
                isolation: strict,
                ..mounted
            }
            .cache_access(),
            CacheAccess::Off
        );
    }
}
