//! Which isolation an instance has and which it needs. `FleetEngine+Isolation.swift`.
//!
//! A forge gives a job to any runner whose labels fit, so an instance is built for the strictest job it could get.

use kinhin_domain::{InstanceSize, IsolationMode, IsolationPolicy, JobOrigin, RuntimeId, VmRecord};

use crate::refusals::Refusals;
use crate::settings::{AccountSettings, Pool, Settings, Systems};

/// Why an instance that is not isolated enough is removed.
pub(crate) const UNFIT: &str = "isolation: built with less than its jobs need";

/// Why a VM is removed whose image is not in the config any more: its labels are nobody's.
const NO_IMAGE: &str = "its image is no longer configured";

/// Why an instance is removed whose runners cannot take every job that is counted for them.
const OLD_LABELS: &str = "its runners lack a label that the config gives them now";

/// Why an instance is removed that would take more than one job.
const REUSED: &str = "its runners take more than one job, and vm.ephemeral does not allow that any more";

/// The mode `record`'s instance was built with. One from before the stamp was built as `shared`; one with a stamp that
/// this build does not know counts as not isolated.
pub(crate) fn built_mode(record: &VmRecord) -> IsolationMode {
    record.isolation.as_deref().map_or(IsolationMode::Shared, |stamp| {
        IsolationMode::from_raw(stamp).unwrap_or(IsolationMode::Off)
    })
}

/// Where `record`'s instance is. One without a runtime is from a build that did not write it, and had only Tart. A restart
/// finds out where it really is.
pub(crate) fn runtime_of(record: &VmRecord) -> RuntimeId {
    record.runtime_id().unwrap_or(RuntimeId::Tart)
}

/// The name of the pool that `record`'s instance is from, if it has one: an image for a VM, else a container pool.
pub(crate) fn pool_name(record: &VmRecord) -> Option<&str> {
    let is_vm = runtime_of(record) == RuntimeId::Tart;
    if is_vm { &record.image } else { &record.pool }.as_deref()
}

/// Whether `record`'s instance serves one job and must not be used after it.
pub(crate) fn is_strict(record: &VmRecord) -> bool {
    built_mode(record) == IsolationMode::Strict
}

/// Whether the runner of `record`'s instance stays on this machine and gets a fresh container for each step.
pub(crate) fn is_outside(record: &VmRecord) -> bool {
    record.outside_runner == Some(true)
}

/// The policy an instance is built and registered with. Which jobs it gets is not known then, so their origin is not.
pub(crate) fn policy(record: &VmRecord) -> IsolationPolicy {
    let policy = if record.isolation.is_some() {
        IsolationPolicy::new(built_mode(record), false, JobOrigin::Unknown)
    } else {
        IsolationPolicy::default()
    };
    // A VM that has to start again keeps what it was made with.
    if record.softnet == Some(true) {
        policy.requiring_softnet()
    } else {
        policy
    }
}

/// The size that the job of `record`'s instance asked for. `None` for the configured one, whatever that is by now.
pub(crate) fn requested_size(record: &VmRecord) -> Option<InstanceSize> {
    let count = |recorded: Option<i64>| recorded.and_then(|count| u32::try_from(count).ok());
    let recorded = count(record.cpus).zip(count(record.memory_gb));
    let size = recorded.map(|(cpus, memory_gb)| InstanceSize { cpus, memory_gb });
    record.requested.and(size)
}

/// The names of the runners in `record`'s instance: its own, or `<id>-r1` and so on when there are several.
pub(crate) fn runner_names(record: &VmRecord, configured: i64) -> Vec<String> {
    let count = record.runners.unwrap_or(configured);
    if count > 1 {
        (1..=count).map(|index| format!("{}-r{index}", record.id)).collect()
    } else {
        vec![record.id.clone()]
    }
}

/// The instance that the runner `name` belongs to.
pub(crate) fn instance_of_runner(name: &str) -> &str {
    let is_index = |index: &str| !index.is_empty() && index.bytes().all(|byte| byte.is_ascii_digit());
    name.rsplit_once("-r")
        .filter(|(_, index)| is_index(index))
        .map_or(name, |(instance, _)| instance)
}

/// Writes into `record` that its runner stays outside, which it only does under `strict` and alone.
pub(crate) fn stamp_outside(record: &mut VmRecord) {
    record.outside_runner = Some(true);
    record.isolation = Some(IsolationMode::Strict.as_str().to_owned());
    record.runners = Some(1);
}

impl Settings {
    /// Why `record`'s instance may get no more jobs, if so. `systems` are those in the VMs.
    pub(crate) fn misfit(&self, record: &VmRecord, refusals: &Refusals, systems: &Systems) -> Option<&'static str> {
        if runtime_of(record) == RuntimeId::Tart && !self.pools.has_image(record.image.as_deref()) {
            return Some(NO_IMAGE);
        }
        if !self.accepts(record, refusals, systems) {
            return Some(UNFIT);
        }
        if record.reused == Some(true) && !self.reuses(record) {
            return Some(REUSED);
        }
        (!self.has_labels(record)).then_some(OLD_LABELS)
    }

    /// Whether `record`'s instance is isolated enough for the jobs of its account. Without a configured account that is
    /// for the jobs of any. `systems` are those in the VMs.
    pub(crate) fn accepts(&self, record: &VmRecord, refusals: &Refusals, systems: &Systems) -> bool {
        let account = record.platform.as_deref().and_then(|name| self.account(name));
        let is_refused = refusals.refuse_record(record, self.pool_of(record).name.as_deref());
        let strictest = || self.accounts.iter().map(|account| account.isolation).min();
        let required = account.map(|account| account.isolation).or_else(strictest);
        // The modes are ordered from the strictest.
        let is_enough = built_mode(record) <= required.unwrap_or(IsolationMode::Strict);
        // A runner outside holds the credential of its account, so it is of use to that one only. One inside may hold none
        // that is good for more than one job.
        let is_apart = if is_outside(record) {
            account.is_some_and(AccountSettings::has_outside_front_end)
        } else {
            !account.is_some_and(AccountSettings::needs_outside_runner)
        };
        if is_refused || !is_apart {
            return false;
        }
        if runtime_of(record) == RuntimeId::Host {
            // Its jobs were sent there without isolation. Who may do that was settled with the route.
            return self.runs(RuntimeId::Host);
        }
        let guest = systems.of(&self.pool_of(record).image);
        let has_fitting_guest = if is_strict(record) {
            runtime_of(record) != RuntimeId::Tart || self.density.allows(record.runners.unwrap_or(1), guest)
        } else {
            self.meets_guest_settings(record)
        };
        is_enough && has_fitting_guest
    }

    /// The mode of a container on `runtime` whose record is lost. It can only have been built without isolation where
    /// some account asks for that, and then it counts as such.
    pub(crate) fn lost_mode(&self, runtime: RuntimeId) -> Option<IsolationMode> {
        let mut modes = self.accounts.iter().map(|account| account.isolation);
        let has_none = runtime != RuntimeId::Host && modes.any(|mode| mode == IsolationMode::Off);
        has_none.then_some(IsolationMode::Off)
    }

    /// Writes into the record of a new instance what it is built with for `account`: a container from `pool`, or without
    /// one an instance on the machine itself. `systems` are those in the VMs.
    pub(crate) fn stamp(
        &self,
        record: &mut VmRecord,
        pool: Option<&Pool>,
        account: &AccountSettings,
        systems: &Systems,
    ) {
        let runtime = pool.map_or(RuntimeId::Host, |pool| pool.runtime);
        record.set_runtime_id(Some(runtime));
        let guest = pool.and_then(|pool| systems.of(&pool.image));
        record.runners = Some(self.density.on(runtime, guest));
        record.softnet = Some(false);
        let Some(pool) = pool else {
            // It has no size, no isolation and no user of its own, whatever the account asks for.
            record.sandbox = Some(false);
            record.runner_sudo = Some(false);
            return;
        };
        record.pool = pool.container_name().map(str::to_owned);
        record.image = pool.vm_name().map(str::to_owned);
        let mode = account.isolation;
        if account.needs_outside_runner() {
            stamp_outside(record);
        }
        let route = self.route(IsolationPolicy::new(mode, false, JobOrigin::Unknown), pool);
        record.softnet = Some(self.has_softnet(pool.runtime, mode));
        record.cpus = Some(pool.shape.cpu);
        record.memory_gb = Some(pool.shape.memory_gb);
        record.isolation = Some(mode.as_str().to_owned());
        record.sandbox = Some(route.runner_sandbox);
        record.runner_sudo = Some(route.runner_user_sudo);
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{BuildKind, HostOs, StepPairings, Timestamp, VmPhase};

    use super::*;
    use crate::refusals::OneJob;
    use crate::settings::tests::{settings_of, settings_on};

    fn record(account: Option<&str>, isolation: Option<&str>) -> VmRecord {
        let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        VmRecord {
            platform: account.map(str::to_owned),
            isolation: isolation.map(str::to_owned),
            ..VmRecord::new("kinhin-1", VmPhase::Ready, created)
        }
    }

    /// `IsolationEngineTests`: what an instance was built with against what its account needs now.
    #[test]
    fn an_instance_must_be_as_isolated_as_its_jobs_need() {
        let account = |name: &str, isolation: &str| {
            format!("{{name: {name}, forge: gitea, scope: a/{name}, instance: 'https://{name}.org', {isolation}}}")
        };
        let entries = [
            account("main", "isolation: strict"),
            account("lax", "isolation: shared"),
        ];
        let settings = settings_of(&entries.join(", "), "");
        let refusals = settings.refusals(|_| OneJob::Held);
        for (account, isolation, fits) in [
            (Some("main"), Some("strict"), true),
            (Some("main"), Some("shared"), false),
            (Some("main"), None, false),
            (Some("lax"), Some("shared"), true),
            (Some("lax"), None, true),
            (Some("lax"), Some("odd"), false),
            // It may get the jobs of any account.
            (None, Some("shared"), false),
            (None, Some("strict"), true),
        ] {
            assert_eq!(
                settings.accepts(&record(account, isolation), &refusals, &Systems::default()),
                fits,
                "{account:?} {isolation:?}"
            );
        }
    }

    /// `FleetEngine.servesOutside`: a helper holds the credential of one account.
    #[test]
    fn a_runner_outside_serves_only_the_account_whose_credential_it_has() {
        let bucket = |isolation: &str| {
            let other = "{name: main, forge: gitea, scope: a/b, instance: 'https://main.org', isolation: strict}";
            let entries = format!("{{name: bucket, forge: bitbucket, scope: a/c, isolation: {isolation}}}, {other}");
            let served = StepPairings::served(BuildKind::Debug, |_| Some("1".to_owned()));
            settings_on(HostOs::Linux, &entries, "").serving(served)
        };
        for (settings, account, is_outside, fits) in [
            (bucket("strict"), Some("bucket"), true, true),
            (bucket("strict"), Some("bucket"), false, false),
            // It is safer than it has to be.
            (bucket("shared"), Some("bucket"), true, true),
            (bucket("shared"), Some("bucket"), false, true),
            (bucket("strict"), Some("main"), true, false),
            (bucket("strict"), Some("main"), false, true),
            (bucket("strict"), None, true, false),
        ] {
            let mut record = record(account, Some("strict"));
            record.outside_runner = is_outside.then_some(true);
            let refusals = settings.refusals(|_| OneJob::Held);
            assert_eq!(
                settings.accepts(&record, &refusals, &Systems::default()),
                fits,
                "{account:?} {is_outside}"
            );
        }
        // Without the pairing there is no such runner, also none from before.
        let unserved = bucket("strict").serving(StepPairings::served(BuildKind::Release, |_| None));
        let refusals = unserved.refusals(|_| OneJob::Held);
        let mut old = record(Some("bucket"), Some("strict"));
        old.set_runtime_id(Some(RuntimeId::Docker));
        stamp_outside(&mut old);
        assert!(!unserved.accepts(&old, &refusals, &Systems::default()));
    }

    /// `FleetEngine.adoptedStamp`: a container whose record is lost counts as what the loosest account builds.
    #[test]
    fn a_lost_container_is_only_as_isolated_as_it_must_have_been() {
        let account = |isolation: &str| {
            format!("{{name: a, forge: gitea, scope: a/b, instance: 'https://a.org', isolation: {isolation}}}")
        };
        for (isolation, expected) in [("strict", None), ("shared", None), ("none", Some(IsolationMode::Off))] {
            let settings = settings_of(&account(isolation), "");
            assert_eq!(settings.lost_mode(RuntimeId::Docker), expected, "{isolation}");
            assert_eq!(settings.lost_mode(RuntimeId::Host), None, "{isolation}");
        }
    }

    #[test]
    fn an_instance_is_registered_with_the_mode_it_was_built_with() {
        assert_eq!(policy(&record(None, Some("shared"))).mode, IsolationMode::Shared);
        assert_eq!(policy(&record(None, None)), IsolationPolicy::default());
    }
}
