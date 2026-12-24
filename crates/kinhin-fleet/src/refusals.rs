//! Where `isolation: strict` starts no runner, and why. `StrictRefusal.swift` and `FleetReconcile+StrictRefusal.swift`.
//!
//! Jobs that wait for such a place wait on. They are no part of the plan, so they cause no failed starts, which would
//! hold back those of others.

mod known;

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;

use kinhin_domain::{Forge, HostOs, IsolationMode, RuntimeId, VmRecord};

use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;
use crate::settings::{AccountSettings, Settings};

pub use known::{RefusedAccount, StrictRefusals, is_one_job_unenforced};

/// The runtimes of this engine.
const RUNTIMES: [RuntimeId; 2] = [RuntimeId::Docker, RuntimeId::Host];

/// Whether the server of an account holds a runner to one job, so that the credential a job can read is good for
/// nothing after it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum OneJob {
    /// It does, or its forge always can.
    Held,
    /// It said that it does not.
    Missing,
    /// Nobody knows: it was not read, which must not count as a yes.
    Unread,
}

impl OneJob {
    /// What `forge` knows about its server.
    pub(crate) fn of(forge: &dyn Forge) -> Self {
        match forge.runners_limited_to_one_job() {
            _ if !forge.one_job_depends_on_release() => Self::Held,
            Some(true) => Self::Held,
            Some(false) => Self::Missing,
            None => Self::Unread,
        }
    }

    /// Why the server may let a runner take more than one job.
    const fn reason(self) -> &'static str {
        match self {
            Self::Unread => {
                "kinhin could not read this server's release (GET /api/v1/version), so it cannot tell whether the \
                 server limits a runner to one job (needs Gitea 1.24+ or Forgejo 15+)"
            }
            Self::Held | Self::Missing => {
                "this server cannot limit a runner to one job (needs Gitea 1.24+ or Forgejo 15+)"
            }
        }
    }
}

/// What makes `strict` start no runner somewhere, for a client with words of its own.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RefusalCode {
    /// A strict container cannot reach the server, which is on this machine or a private network.
    PrivateServer,
    /// All containers here share one virtual machine.
    SharedVm,
    /// The server does not hold a runner to one job, or nobody knows whether it does.
    NoOneJobLimit,
}

/// Why `strict` starts no runner somewhere. The texts are those of Swift.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Refusal {
    code: RefusalCode,
    reason: String,
    remedy: &'static str,
}

impl fmt::Display for Refusal {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let Self { reason, remedy, .. } = self;
        write!(
            formatter,
            "isolation: strict refuses this: {reason}. {remedy} (docs/isolation.md)"
        )
    }
}

impl Refusal {
    /// A server that a strict container cannot reach, which only has the public internet.
    pub(crate) fn private_server(host: &str) -> Self {
        Self {
            code: RefusalCode::PrivateServer,
            reason: format!(
                "{host} is on this machine or a private network, which a strict runner cannot reach, so it could never \
                 register"
            ),
            remedy: "Set isolation: shared to use it (at the top level for an account with many repositories)",
        }
    }

    /// Docker where all containers share one VM, on a machine with `os`. A Linux one keeps it.
    fn docker(os: HostOs) -> Option<Self> {
        let name = match os {
            HostOs::Linux => return None,
            HostOs::MacOs => "macOS",
            HostOs::Windows => "Windows",
        };
        Some(Self {
            code: RefusalCode::SharedVm,
            reason: format!("the Docker runtime on {name} puts every runner in one shared VM"),
            remedy: "Remove it, or set isolation: shared for the repositories that need it",
        })
    }

    /// A server that does not hold a runner to one job, in a fleet with no strict container to hide the runner's
    /// credential in.
    fn server(one_job: OneJob) -> Self {
        Self {
            code: RefusalCode::NoOneJobLimit,
            reason: format!(
                "{}, and this fleet has no strict container (an Apple container pool, or Docker on a Linux host) to \
                 hide the runner's credential from its job in, so a job could read it and take other jobs, also after \
                 the instance is deleted",
                one_job.reason()
            ),
            remedy: "Add an Apple container pool (or Docker on a Linux host), upgrade the server (Forgejo 11 LTS can \
                     go straight to 15 LTS), or set isolation: shared to use it (at the top level for an account with \
                     many repositories)",
        }
    }

    /// Jobs of such a server on the machine itself. The strict containers of the fleet still serve it.
    pub(crate) fn on_host(one_job: OneJob) -> Self {
        Self {
            code: RefusalCode::NoOneJobLimit,
            reason: format!(
                "{}; kinhin hides the runner's credential from its job only in a strict container, and a job on the \
                 host runs as its runner's user and can read it",
                one_job.reason()
            ),
            remedy: "Route its jobs to an Apple container (or Docker on a Linux host), upgrade the server (Forgejo 11 \
                     LTS can go straight to 15 LTS), or set isolation: shared to use this one (at the top level for an \
                     account with many repositories)",
        }
    }
}

/// Every refusal there is now.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Refusals {
    /// Each configured account with the runtimes it gets no runner on.
    accounts: BTreeMap<String, BTreeSet<RuntimeId>>,
    /// The parts of the config that start nothing, for the user: those that are refused as a whole, then the others.
    entries: Vec<(String, Refusal)>,
}

impl Refusals {
    /// Whether `account` gets no runner on `runtime`.
    pub(crate) fn refuse(&self, account: &str, runtime: RuntimeId) -> bool {
        self.accounts.get(account).is_some_and(|on| on.contains(&runtime))
    }

    /// Whether `account` gets no runner at all.
    pub(crate) fn refuse_all_of(&self, account: &str) -> bool {
        RUNTIMES.into_iter().all(|runtime| self.refuse(account, runtime))
    }

    /// Whether no account gets a runner on `runtime`.
    pub(crate) fn refuse_everyone(&self, runtime: RuntimeId) -> bool {
        self.accounts.values().all(|on| on.contains(&runtime))
    }

    /// Whether the instance of `record` may get no job, for the forge of its account or, without one, of any.
    pub(crate) fn refuse_record(&self, record: &VmRecord) -> bool {
        let runtime = runtime_of(record);
        let account = record.platform.as_deref();
        match account.filter(|account| self.accounts.contains_key(*account)) {
            Some(account) => self.refuse(account, runtime),
            None => self.refuse_everyone(runtime),
        }
    }

    /// Each account with a runtime it gets no runner on.
    pub(crate) fn pairs(&self) -> BTreeSet<(String, RuntimeId)> {
        let accounts = self.accounts.iter();
        accounts
            .flat_map(|(account, on)| on.iter().map(|runtime| (account.clone(), *runtime)))
            .collect()
    }

    /// The line for the status; `None` when nothing is refused.
    fn message(&self) -> Option<String> {
        let keys: Vec<_> = self.entries.iter().map(|(key, _)| key.as_str()).collect();
        (!keys.is_empty()).then(|| {
            format!(
                "isolation: strict refuses {}; jobs that need strict wait there (kinhin doctor says why; isolation: \
                 shared lets them run)",
                keys.join(", ")
            )
        })
    }
}

impl Settings {
    /// What is refused, when `one_job` says what the server of each account does.
    pub(crate) fn refusals(&self, one_job: impl Fn(&str) -> OneJob) -> Refusals {
        let mut refusals = Refusals::default();
        let mut partial = Vec::new();
        let shared_vm = Refusal::docker(self.os);
        let mut has_strict = false;
        for account in &self.accounts {
            let name = account.name();
            let is_strict = account.isolation == IsolationMode::Strict;
            has_strict |= is_strict;
            let refused = if is_strict {
                refuse_account(account, one_job(name), shared_vm.is_some())
            } else {
                Vec::new()
            };
            let mut on = BTreeSet::new();
            on.extend(shared_vm.iter().filter(|_| is_strict).map(|_| RuntimeId::Docker));
            on.extend(refused.iter().map(|(runtime, _)| *runtime));
            let key = format!("accounts.{name}");
            match refused.as_slice() {
                [(_, refusal), _] => refusals.entries.push((key, refusal.clone())),
                [(RuntimeId::Host, _)] if !account.has_host_route => {}
                [(runtime, refusal)] => partial.push((format!("{key} on {}", runtime.as_str()), refusal.clone())),
                _ => {}
            }
            refusals.accounts.insert(name.to_owned(), on);
        }
        let docker = shared_vm.filter(|_| has_strict);
        refusals
            .entries
            .extend(docker.map(|refusal| ("docker".to_owned(), refusal)));
        refusals.entries.extend(partial);
        refusals
    }
}

/// Where a strict account gets no runner for what its server is: nowhere, on one runtime, or on both.
fn refuse_account(account: &AccountSettings, one_job: OneJob, is_docker_refused: bool) -> Vec<(RuntimeId, Refusal)> {
    let everywhere = |refusal: Refusal| RUNTIMES.map(|runtime| (runtime, refusal.clone())).to_vec();
    let private = account.private_server.as_deref().map(Refusal::private_server);
    match private {
        // The machine itself reaches such a server.
        Some(refusal) if !account.has_host_route => return everywhere(refusal),
        _ => {}
    }
    let is_held = one_job == OneJob::Held;
    // Only a strict container hides the credential, and there is none for this account.
    if !is_held && (is_docker_refused || private.is_some()) {
        return everywhere(Refusal::server(one_job));
    }
    let docker = private.map(|refusal| (RuntimeId::Docker, refusal));
    let host = (!is_held).then(|| (RuntimeId::Host, Refusal::on_host(one_job)));
    docker.into_iter().chain(host).collect()
}

impl Fleet {
    /// What is refused now. An account without a forge gets no runner anyway.
    pub(crate) fn refusals(&self) -> Refusals {
        let forges = self.forges();
        self.parts.settings.refusals(|account| {
            let forge = forges.get(account);
            forge.map_or(OneJob::Held, |forge| OneJob::of(&**forge))
        })
    }

    /// Shows what is refused in the status, and says in the log why, once until it changes.
    pub(crate) fn show_refusals(&self) {
        let refusals = self.refusals();
        let before = std::mem::replace(&mut *lock(&self.refused), refusals.entries.clone());
        if before == refusals.entries {
            return;
        }
        let message = refusals.message();
        if let Some(message) = &message {
            self.warn("engine", message);
        }
        for (key, refusal) in refusals.entries.iter().filter(|entry| !before.contains(entry)) {
            self.warn("engine", &format!("{key}: {refusal}"));
        }
        self.board.alert("isolation", message);
    }
}

#[cfg(test)]
mod tests {
    use RuntimeId::{Docker, Host};
    use kinhin_testkit::forge::FakeForge;

    use super::*;
    use crate::settings::tests::settings_on;

    const HOST_ROUTE: &str =
        "runtimes: {routes: [{pattern: acme/api@Deploy, runtime: host, consent: true, isolation: none}]}\n";

    fn account(server: &str) -> String {
        format!("{{name: main, forge: gitea, scope: acme/api, instance: 'https://{server}'}}")
    }

    /// What is refused on a machine with `os`: the runtimes of `main`, and the entries.
    fn refused(os: HostOs, server: &str, more: &str, one_job: OneJob) -> (Vec<RuntimeId>, Vec<String>) {
        let refusals = settings_on(os, &account(server), more).refusals(|_| one_job);
        let on = [Docker, Host].into_iter().filter(|on| refusals.refuse("main", *on));
        (
            on.collect(),
            refusals.entries.iter().map(|(key, _)| key.clone()).collect(),
        )
    }

    /// `OneJobRunnerTests` and `StrictRefusalEngineTests`, as a table.
    #[test]
    fn strict_starts_a_runner_only_where_its_credential_is_safe() {
        use HostOs::{Linux, MacOs, Windows};
        use OneJob::{Held, Missing, Unread};
        const PUBLIC: &str = "git.example.com";
        const PRIVATE: &str = "10.0.0.1";
        let (route, shared) = (HOST_ROUTE, format!("{HOST_ROUTE}isolation: shared"));
        let shared = shared.as_str();
        for (os, server, more, one_job, on, entries) in [
            (Linux, PUBLIC, route, Held, vec![], ""),
            (Linux, PUBLIC, route, Missing, vec![Host], "accounts.main on host"),
            (Linux, PUBLIC, route, Unread, vec![Host], "accounts.main on host"),
            // A label can send a job there too. Nobody asked for that here, so nobody is told.
            (Linux, PUBLIC, "", Missing, vec![Host], ""),
            (Linux, PRIVATE, "", Held, vec![Docker, Host], "accounts.main"),
            // The machine itself reaches its server. In Swift Docker is tried, and never registers.
            (Linux, PRIVATE, route, Held, vec![Docker], "accounts.main on docker"),
            (Linux, PRIVATE, route, Missing, vec![Docker, Host], "accounts.main"),
            (Linux, PRIVATE, shared, Missing, vec![], ""),
            (MacOs, PUBLIC, route, Held, vec![Docker], "docker"),
            (Windows, PUBLIC, route, Held, vec![Docker], "docker"),
            (
                MacOs,
                PUBLIC,
                route,
                Unread,
                vec![Docker, Host],
                "accounts.main, docker",
            ),
            (
                MacOs,
                PRIVATE,
                route,
                Held,
                vec![Docker],
                "docker, accounts.main on docker",
            ),
            (MacOs, PUBLIC, shared, Missing, vec![], ""),
        ] {
            let found = refused(os, server, more, one_job);
            assert_eq!(
                (found.0, found.1.join(", ")),
                (on, entries.to_owned()),
                "{os:?} {server} {more} {one_job:?}"
            );
        }
    }

    /// `StrictRefusalTests`: the texts, which the user sees.
    #[test]
    fn a_refusal_says_why_and_what_to_do() {
        let settings = settings_on(HostOs::Linux, &account("git.example.com"), HOST_ROUTE);
        let refusals = settings.refusals(|_| OneJob::Missing);
        assert_eq!(
            refusals.message().unwrap(),
            "isolation: strict refuses accounts.main on host; jobs that need strict wait there (kinhin doctor says \
             why; isolation: shared lets them run)"
        );
        assert_eq!(refusals.entries.len(), 1);
        let (_, refusal) = &refusals.entries[0];
        assert_eq!(
            refusal.to_string(),
            "isolation: strict refuses this: this server cannot limit a runner to one job (needs Gitea 1.24+ or \
             Forgejo 15+); kinhin hides the runner's credential from its job only in a strict container, and a job on \
             the host runs as its runner's user and can read it. Route its jobs to an Apple container (or Docker on a \
             Linux host), upgrade the server (Forgejo 11 LTS can go straight to 15 LTS), or set isolation: shared to \
             use this one (at the top level for an account with many repositories) (docs/isolation.md)"
        );
        let unread = Refusal::server(OneJob::Unread).to_string();
        assert!(
            unread.contains("could not read this server's release (GET /api/v1/version)"),
            "{unread}"
        );
        assert!(unread.contains("this fleet has no strict container"), "{unread}");
        let docker = |os| Refusal::docker(os).map(|refusal| refusal.to_string());
        assert_eq!(docker(HostOs::Linux), None);
        assert_eq!(
            docker(HostOs::MacOs).unwrap(),
            "isolation: strict refuses this: the Docker runtime on macOS puts every runner in one shared VM. Remove \
             it, or set isolation: shared for the repositories that need it (docs/isolation.md)"
        );
        assert_eq!(settings.refusals(|_| OneJob::Held).message(), None);
    }

    #[test]
    fn an_instance_without_a_known_account_may_serve_any() {
        let near = "{name: near, forge: gitea, scope: a/b, instance: 'https://10.0.0.1'}";
        let settings = settings_on(HostOs::Linux, &format!("{near}, {}", account("git.example.com")), "");
        let refusals = settings.refusals(|_| OneJob::Held);
        let now = kinhin_domain::Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        let record = |account: Option<&str>| VmRecord {
            platform: account.map(str::to_owned),
            ..VmRecord::new("kinhin-1", kinhin_domain::VmPhase::Ready, now)
        };
        assert!(refusals.refuse_record(&record(Some("near"))));
        assert!(!refusals.refuse_record(&record(Some("main"))));
        assert!(!refusals.refuse_record(&record(Some("gone"))) && !refusals.refuse_record(&record(None)));
        assert!(refusals.refuse_all_of("near") && !refusals.refuse_everyone(Docker));
        let pairs = refusals.pairs().into_iter().collect::<Vec<_>>();
        assert_eq!(pairs, [("near".to_owned(), Docker), ("near".to_owned(), Host)]);
    }

    /// Only Gitea and Forgejo have servers that cannot. What is not known is no yes.
    #[test]
    fn a_server_has_to_show_that_it_holds_a_runner_to_one_job() {
        let forge = FakeForge::gitea();
        assert_eq!(OneJob::of(&forge), OneJob::Held, "it does not depend on its release");
        let forge = forge.with_releases();
        for (is_limited, expected) in [
            (None, OneJob::Unread),
            (Some(false), OneJob::Missing),
            (Some(true), OneJob::Held),
        ] {
            forge.set_limited_to_one_job(is_limited);
            assert_eq!(OneJob::of(&forge), expected);
        }
    }
}
