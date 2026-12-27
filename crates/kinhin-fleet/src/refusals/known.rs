//! What `isolation: strict` refuses, for someone who asks before a fleet runs: the doctor and the setup.

use std::path::Path;

use kinhin_core::os::Os;
use kinhin_domain::RuntimeId;

use super::{OneJob, Refusal, RefusalCode};
use crate::one_job::MARKS;
use crate::settings::Settings;

/// What `isolation: strict` refuses in a config, as far as it is known.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct StrictRefusals {
    /// The parts of the config that start nothing, such as `docker` or `accounts.work on host`, each with the reason and
    /// what helps.
    pub entries: Vec<(String, String)>,
    /// The accounts that get no runner at all.
    pub accounts: Vec<RefusedAccount>,
}

/// An account that `isolation: strict` starts no runner for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RefusedAccount {
    /// Its name.
    pub name: String,
    /// What makes it so.
    pub code: RefusalCode,
    /// The same in words, with what helps.
    pub reason: String,
}

/// Whether a fleet with its state in the folder `state` found that the server of `account` cannot hold a runner to one
/// job.
#[must_use]
pub fn is_one_job_unenforced(os: &dyn Os, state: &Path, account: &str) -> bool {
    os.metadata(&state.join(MARKS).join(account)).is_ok()
}

impl Settings {
    /// What `isolation: strict` refuses. Only a server itself tells whether it holds a runner to one job, so
    /// `is_unenforced` says what is known of that of an account, such as [`is_one_job_unenforced`].
    #[must_use]
    pub fn strict_refusals(&self, is_unenforced: impl Fn(&str) -> bool) -> StrictRefusals {
        let refusals = self.refusals(|account| {
            if is_unenforced(account) {
                OneJob::Missing
            } else {
                OneJob::Held
            }
        });
        let refused = self.accounts.iter().filter_map(|account| {
            let name = account.name();
            let is_left = |on: &RuntimeId| {
                let has_jobs = *on != RuntimeId::Host || account.has_host_route;
                has_jobs && !refusals.refuse(name, *on)
            };
            if refusals.places.iter().any(is_left) {
                return None;
            }
            let key = format!("accounts.{name}");
            let own = |(entry, _): &&(String, Refusal)| *entry == key;
            // Else it is the containers themselves that strict refuses.
            let shared = |(entry, _): &&(String, Refusal)| !entry.starts_with("accounts.");
            let mut entries = refusals.entries.iter();
            let why = entries
                .clone()
                .find(own)
                .or_else(|| entries.find(shared))
                .map(|(_, why)| why);
            why.map(|why| RefusedAccount {
                name: name.to_owned(),
                code: why.code,
                reason: why.to_string(),
            })
        });
        StrictRefusals {
            accounts: refused.collect(),
            entries: refusals
                .entries
                .iter()
                .map(|(key, why)| (key.clone(), why.to_string()))
                .collect(),
        }
    }

    /// Why no runner is started on the machine itself, if a route asks for isolation there.
    #[must_use]
    pub fn host_refusal(&self) -> Option<String> {
        self.host.as_ref()?.refusal()
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use kinhin_core::os::SystemOs;
    use kinhin_domain::HostOs;

    use super::*;
    use crate::one_job::OneJobMarks;
    use crate::settings::tests::settings_on;

    const HOST_ROUTE: &str =
        "runtimes: {routes: [{pattern: acme/api@Deploy, runtime: host, consent: true, isolation: none}]}\n";

    fn names(found: &[(String, String)]) -> Vec<&str> {
        found.iter().map(|(name, _)| name.as_str()).collect()
    }

    fn accounts(found: &StrictRefusals) -> Vec<(&str, RefusalCode)> {
        let accounts = found.accounts.iter();
        accounts.map(|refused| (refused.name.as_str(), refused.code)).collect()
    }

    #[test]
    fn an_account_is_refused_when_nothing_is_left_for_it() {
        let account =
            |server: &str| format!("{{name: main, forge: gitea, scope: acme/api, instance: 'https://{server}'}}");
        let known = |os, server, more| settings_on(os, &account(server), more).strict_refusals(|_| false);
        let (public, private) = ("git.example.com", "10.0.0.1");
        assert_eq!(known(HostOs::Linux, public, ""), StrictRefusals::default());

        let found = known(HostOs::Linux, private, "");
        assert_eq!(
            (names(&found.entries), accounts(&found)),
            (vec!["accounts.main"], vec![("main", RefusalCode::PrivateServer)])
        );
        let why = &found.accounts[0].reason;
        assert!(
            why.contains("10.0.0.1 is on this machine or a private network"),
            "{why}"
        );
        // The machine itself reaches it.
        let found = known(HostOs::Linux, private, HOST_ROUTE);
        assert_eq!(
            (names(&found.entries), accounts(&found)),
            (vec!["accounts.main on docker"], vec![])
        );

        for os in [HostOs::MacOs, HostOs::Windows] {
            let found = known(os, public, "");
            assert_eq!(
                (names(&found.entries), accounts(&found)),
                (vec!["docker"], vec![("main", RefusalCode::SharedVm)])
            );
            assert!(found.accounts[0].reason.contains("one shared VM"), "{found:?}");
            assert_eq!(known(os, public, "isolation: shared"), StrictRefusals::default());
        }
    }

    #[test]
    fn a_server_that_cannot_hold_a_runner_to_one_job_gets_none_here() {
        let account = "{name: main, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
        let settings = settings_on(HostOs::Linux, account, HOST_ROUTE);
        let refusals = settings.strict_refusals(|account| account == "main");
        assert_eq!(names(&refusals.entries), ["accounts.main on host"]);
        assert_eq!(refusals.accounts, []);
        assert_eq!(settings.host_refusal(), None);
        // With no strict container to hide the credential in, nothing is left.
        let refusals = settings_on(HostOs::MacOs, account, HOST_ROUTE).strict_refusals(|_| true);
        assert_eq!(accounts(&refusals), [("main", RefusalCode::NoOneJobLimit)]);
    }

    /// Both ends use the same files.
    #[test]
    fn what_a_fleet_recorded_is_found_again() {
        let folder = tempfile::tempdir().unwrap();
        let marks = OneJobMarks::new(Arc::new(SystemOs), folder.path().join(MARKS));
        let is_marked = |account| is_one_job_unenforced(&SystemOs, folder.path(), account);
        assert!(!is_marked("main"));
        marks.record("main", false).unwrap();
        assert!(is_marked("main") && !is_marked("other"));

        // The sample of the Swift engine.
        let samples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state");
        assert!(is_one_job_unenforced(&SystemOs, &samples, "my-team_2"));
    }

    #[test]
    fn a_route_that_asks_for_isolation_starts_nothing_here() {
        let account = "{name: main, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
        let unset = HOST_ROUTE.replace(", isolation: none", "") + "isolation: strict\n";
        let settings = settings_on(HostOs::Linux, account, &unset);
        assert!(settings.host_refusal().unwrap().contains("acme/api@Deploy"));
        assert_eq!(settings_on(HostOs::Linux, account, "").host_refusal(), None);
    }
}
