//! Which isolation an instance has and which it needs. `FleetEngine+Isolation.swift`.
//!
//! A forge gives a job to any runner whose labels fit, so an instance is built for the strictest job it could get.

use kinhin_domain::{IsolationMode, IsolationPolicy, JobOrigin, RuntimeId, VmRecord};

use crate::refusals::Refusals;
use crate::settings::Settings;

/// Why an instance that [`Settings::accepts`] refuses is removed.
pub(crate) const UNFIT: &str = "isolation: built with less than its jobs need";

/// The mode `record`'s instance was built with. One from before the stamp was built as `shared`; one with a stamp that
/// this build does not know counts as not isolated.
pub(crate) fn built_mode(record: &VmRecord) -> IsolationMode {
    record.isolation.as_deref().map_or(IsolationMode::Shared, |stamp| {
        IsolationMode::from_raw(stamp).unwrap_or(IsolationMode::Off)
    })
}

/// Where `record`'s instance is. One without a runtime is from a build that did not write it, and this engine has no
/// other than these two.
pub(crate) fn runtime_of(record: &VmRecord) -> RuntimeId {
    if record.runtime_id() == Some(RuntimeId::Host) {
        RuntimeId::Host
    } else {
        RuntimeId::Docker
    }
}

/// Whether `record`'s instance serves one job and must not be used after it.
pub(crate) fn is_strict(record: &VmRecord) -> bool {
    built_mode(record) == IsolationMode::Strict
}

/// The policy an instance is built and registered with. Which jobs it gets is not known then, so their origin is not.
pub(crate) fn policy(record: &VmRecord) -> IsolationPolicy {
    if record.isolation.is_some() {
        IsolationPolicy::new(built_mode(record), false, JobOrigin::Unknown)
    } else {
        IsolationPolicy::default()
    }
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

impl Settings {
    /// Whether `record`'s instance is isolated enough for the jobs of its account. Without a configured account that is
    /// for the jobs of any.
    pub(crate) fn accepts(&self, record: &VmRecord, refusals: &Refusals) -> bool {
        let account = record.platform.as_deref().and_then(|name| self.account(name));
        let is_refused = refusals.refuse_record(record);
        let strictest = || self.accounts.iter().map(|account| account.isolation).min();
        let required = account.map(|account| account.isolation).or_else(strictest);
        // The modes are ordered from the strictest.
        let is_enough = built_mode(record) <= required.unwrap_or(IsolationMode::Strict);
        let is_foreign = record.outside_runner == Some(true);
        if runtime_of(record) == RuntimeId::Host {
            // Its jobs were sent there without isolation. Who may do that was settled with the route.
            return !is_refused && !is_foreign && self.runs(RuntimeId::Host);
        }
        !is_refused && is_enough && !is_foreign && (is_strict(record) || self.meets_guest_settings(record))
    }

    /// The mode of a container on `runtime` whose record is lost. It can only have been built without isolation where
    /// some account asks for that, and then it counts as such.
    pub(crate) fn lost_mode(&self, runtime: RuntimeId) -> Option<IsolationMode> {
        let mut modes = self.accounts.iter().map(|account| account.isolation);
        let has_none = runtime != RuntimeId::Host && modes.any(|mode| mode == IsolationMode::Off);
        has_none.then_some(IsolationMode::Off)
    }

    /// Writes into the record of a new instance on `runtime` what it is built with. `account` is the isolation of the
    /// one it is for.
    pub(crate) fn stamp(&self, record: &mut VmRecord, runtime: RuntimeId, account: IsolationMode) {
        record.set_runtime_id(Some(runtime));
        record.runners = Some(self.runners);
        record.softnet = Some(false);
        if runtime == RuntimeId::Host {
            // It has no size, no isolation and no user of its own, whatever the account asks for.
            record.sandbox = Some(false);
            record.runner_sudo = Some(false);
            return;
        }
        let route = self.route(IsolationPolicy::new(account, false, JobOrigin::Unknown));
        record.cpus = Some(self.shape.cpu);
        record.memory_gb = Some(self.shape.memory_gb);
        record.isolation = Some(account.as_str().to_owned());
        record.sandbox = Some(route.runner_sandbox);
        record.runner_sudo = Some(route.runner_user_sudo);
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{Timestamp, VmPhase};

    use super::*;
    use crate::refusals::OneJob;
    use crate::settings::tests::settings_of;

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
                settings.accepts(&record(account, isolation), &refusals),
                fits,
                "{account:?} {isolation:?}"
            );
        }
        let outside = VmRecord {
            outside_runner: Some(true),
            ..record(Some("main"), Some("strict"))
        };
        assert!(!settings.accepts(&outside, &refusals));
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
