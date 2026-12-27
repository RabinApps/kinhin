//! Where `isolation: strict` starts no runner, and why. `StrictRefusal.swift` and `FleetReconcile+StrictRefusal.swift`.
//!
//! Jobs that wait for such a place wait on. They are no part of the plan, so they cause no failed starts, which would
//! hold back those of others.

mod known;

use std::borrow::Cow;
use std::collections::{BTreeMap, BTreeSet};
use std::fmt;

use kinhin_domain::{Forge, ForgeId, HostOs, IsolationMode, RuntimeId, StepFrontEnd, StepPairings, VmRecord};
use kinhin_forges::bitbucket::bitbucket_guest_platform;

use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;
use crate::settings::{AccountSettings, Pool, Settings, Systems};

pub use known::{RefusedAccount, StrictRefusals, is_one_job_unenforced};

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
    /// The containers of a pool can do more than a strict one may.
    WidenedContainer,
    /// The server does not hold a runner to one job, or nobody knows whether it does.
    NoOneJobLimit,
    /// The runner's credential is good for more than one job, so the runner has to stay outside its guest, which it cannot
    /// there.
    OutsideRunner,
}

/// Why `strict` starts no runner somewhere. The texts are those of Swift.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Refusal {
    code: RefusalCode,
    reason: String,
    remedy: Cow<'static, str>,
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
            remedy: Cow::Borrowed(
                "Set isolation: shared to use it (at the top level for an account with many repositories)",
            ),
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
            remedy: Cow::Borrowed("Remove it, or set isolation: shared for the repositories that need it"),
        })
    }

    /// A pool of containers with more access than strict gives, for `reason`.
    fn widened(reason: &str) -> Self {
        Self {
            code: RefusalCode::WidenedContainer,
            reason: reason.to_owned(),
            remedy: Cow::Borrowed("Remove it, or set isolation: shared for the repositories that need it"),
        }
    }

    /// Bitbucket's jobs in the VMs of an image whose system and labels disagree. Its runner is made with the labels, and
    /// Bitbucket sends it the steps they ask for.
    fn outside_image() -> Self {
        Self {
            code: RefusalCode::OutsideRunner,
            reason:
                "this Tart image is Linux without a linux label, or macOS with one, so its Bitbucket runner would take \
                     steps meant for the other system"
                    .to_owned(),
            remedy: Cow::Borrowed(
                "Give a Linux image (or its pool) a linux label and a macOS one none, or set isolation: shared",
            ),
        }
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
            remedy: Cow::Borrowed(
                "Add an Apple container pool (or Docker on a Linux host), upgrade the server (Forgejo 11 LTS can go \
                 straight to 15 LTS), or set isolation: shared to use it (at the top level for an account with many \
                 repositories)",
            ),
        }
    }

    /// Jobs of such a server on the machine itself or, with `is_vm`, in a VM. The strict containers of the fleet still
    /// serve it.
    pub(crate) fn beside_container(one_job: OneJob, is_vm: bool) -> Self {
        let reader = if is_vm {
            "a job in a VM can be root and read it"
        } else {
            "a job on the host runs as its runner's user and can read it"
        };
        Self {
            code: RefusalCode::NoOneJobLimit,
            reason: format!(
                "{}; kinhin hides the runner's credential from its job only in a strict container, and {reader}",
                one_job.reason()
            ),
            remedy: Cow::Borrowed(
                "Route its jobs to an Apple container (or Docker on a Linux host), upgrade the server (Forgejo 11 LTS \
                 can go straight to 15 LTS), or set isolation: shared to use this one (at the top level for an account \
                 with many repositories)",
            ),
        }
    }

    /// A fleet with nowhere to keep a Bitbucket runner apart from its steps, where `pairings` are served on a machine with
    /// `os`.
    fn outside_nowhere(pairings: &StepPairings, os: HostOs) -> Self {
        let places = pairings.places(StepFrontEnd::AtlassianTart, os, false);
        Self {
            code: RefusalCode::OutsideRunner,
            reason: format!(
                "strict Bitbucket jobs run only in {places}, and this fleet has no Tart pool and no Apple container pool \
                 that strict allows"
            ),
            remedy: Cow::Borrowed(if os == HostOs::MacOs {
                "Give the fleet a Tart pool (a runtimes: section, with tart on), or an Apple container pool without \
                 docker: true or widening flags:, or set isolation: shared to use it"
            } else {
                // Neither exists here.
                "Set isolation: shared to use it here, or run it on a Mac"
            }),
        }
    }

    /// Bitbucket's jobs on the machine itself. The strict containers of the fleet still serve them.
    fn outside_on_host(pairings: &StepPairings, os: HostOs) -> Self {
        let places = |one| pairings.places(StepFrontEnd::AtlassianTart, os, one);
        Self {
            code: RefusalCode::OutsideRunner,
            reason: format!(
                "a Bitbucket step on the host runs as the same user as its runner and can read its OAuth secret; only {} \
                 keep the runner apart",
                places(false)
            ),
            remedy: Cow::Owned(format!(
                "Route its jobs to {}, or set isolation: shared to use this one (at the top level for an account with \
                 many repositories)",
                places(true)
            )),
        }
    }
}

/// Every refusal there is now.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Refusals {
    /// The runtimes of this fleet, and always the machine itself: a label can send a job there.
    places: Vec<RuntimeId>,
    /// Each configured account with the runtimes it gets no runner on.
    accounts: BTreeMap<String, BTreeSet<RuntimeId>>,
    /// The strict accounts, which get no runner in the `widened` pools.
    strict: BTreeSet<String>,
    /// The named container pools that strict starts nothing in.
    widened: BTreeSet<String>,
    /// The Tart images that an account whose runner stays outside gets no VM of, by its name. "" is the default image. Each
    /// such account is in here.
    images: BTreeMap<String, BTreeSet<String>>,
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
        self.places.iter().all(|runtime| self.refuse(account, *runtime))
    }

    /// Whether `account` gets no runner in the container pool or the VMs of the image `name` on `runtime`. `None` is what has
    /// no name of its own.
    pub(crate) fn refuse_in(&self, account: &str, runtime: RuntimeId, name: Option<&str>) -> bool {
        let is_part_refused = match runtime {
            RuntimeId::AppleContainer => {
                self.strict.contains(account) && name.is_some_and(|name| self.widened.contains(name))
            }
            RuntimeId::Tart => {
                let images = self.images.get(account);
                images.is_some_and(|images| images.contains(name.unwrap_or_default()))
            }
            _ => false,
        };
        is_part_refused || self.refuse(account, runtime)
    }

    /// Whether no account gets a runner there.
    pub(crate) fn refuse_everyone_in(&self, runtime: RuntimeId, name: Option<&str>) -> bool {
        self.accounts
            .keys()
            .all(|account| self.refuse_in(account, runtime, name))
    }

    /// Whether no account has runners inside their guests.
    pub(crate) fn keep_every_runner_outside(&self) -> bool {
        self.accounts.keys().all(|account| self.images.contains_key(account))
    }

    /// The accounts whose runners stay outside, each with the Tart images it gets no VM of.
    pub(crate) const fn outside_images(&self) -> &BTreeMap<String, BTreeSet<String>> {
        &self.images
    }

    /// The named container pools that no account gets a runner in.
    pub(crate) fn closed_pools(&self) -> BTreeSet<String> {
        let is_closed = self.accounts.keys().all(|account| self.strict.contains(account));
        self.widened.iter().filter(|_| is_closed).cloned().collect()
    }

    /// Whether the instance of `record`, from the container pool or image `name` if it has one, may get no job, for the
    /// forge of its account or, without one, of any.
    pub(crate) fn refuse_record(&self, record: &VmRecord, name: Option<&str>) -> bool {
        let runtime = runtime_of(record);
        let account = record.platform.as_deref();
        match account.filter(|account| self.accounts.contains_key(*account)) {
            Some(account) => self.refuse_in(account, runtime, name),
            None => self.refuse_everyone_in(runtime, name),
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
                "isolation: strict refuses {}; jobs that need strict wait there; isolation: shared lets them run \
                 (`kinhin doctor` says why)",
                keys.join(", ")
            )
        })
    }
}

impl Settings {
    /// What is refused as far as the config tells, when `one_job` says what the server of each account does.
    pub(crate) fn refusals(&self, one_job: impl Fn(&str) -> OneJob) -> Refusals {
        self.refusals_with(&self.systems, one_job)
    }

    /// The same where `systems` are those in the VMs.
    pub(crate) fn refusals_with(&self, systems: &Systems, one_job: impl Fn(&str) -> OneJob) -> Refusals {
        let used: Vec<_> = self.pools.runtimes().collect();
        let has_docker = used.contains(&RuntimeId::Docker);
        let mut refusals = Refusals {
            places: used.into_iter().chain([RuntimeId::Host]).collect(),
            ..Refusals::default()
        };
        // Windows containers share no VM, but nothing holds them in.
        let docker_pool = self.pools.on(RuntimeId::Docker).next();
        let windows = docker_pool
            .and_then(|pool| pool.widened.as_deref())
            .map(Refusal::widened);
        let docker = windows.or_else(|| Refusal::docker(self.os)).filter(|_| has_docker);
        let (widened, sound): (Vec<_>, Vec<_>) = self
            .pools
            .on(RuntimeId::AppleContainer)
            .filter(|pool| pool.is_enabled)
            .partition(|pool| pool.widened.is_some());
        let hyperv = self
            .pools
            .on(RuntimeId::HyperV)
            .find_map(|pool| pool.widened.as_deref());
        let hyperv = hyperv.map(Refusal::widened);
        // Where strict starts nothing, whichever account asks.
        let mut closed = BTreeSet::new();
        closed.extend(docker.as_ref().map(|_| RuntimeId::Docker));
        closed.extend(hyperv.as_ref().map(|_| RuntimeId::HyperV));
        closed.extend(widened.first().filter(|_| sound.is_empty()).map(|pool| pool.runtime));
        let has_container = refusals
            .places
            .iter()
            .any(|on| matches!(on, RuntimeId::Docker | RuntimeId::AppleContainer) && !closed.contains(on));
        let mut partial = Vec::new();
        for account in &self.accounts {
            let name = account.name();
            let is_strict = account.isolation == IsolationMode::Strict;
            let refused = if account.needs_outside_runner() {
                let images = self.images_of_another_system(account, systems);
                let refused = self.refuse_outside_runner(&refusals.places, &closed, &images);
                refusals.images.insert(name.to_owned(), images);
                refused
            } else if is_strict {
                refuse_account(account, one_job(name), has_container, &refusals.places)
            } else {
                Vec::new()
            };
            let mut on = BTreeSet::new();
            if is_strict {
                refusals.strict.insert(name.to_owned());
                on.clone_from(&closed);
            }
            on.extend(refused.iter().map(|(runtime, _)| *runtime));
            let images = refusals.images.get(name);
            on.extend(
                images
                    .filter(|images| self.has_no_other(images))
                    .map(|_| RuntimeId::Tart),
            );
            refusals.accounts.insert(name.to_owned(), on);
            let key = format!("accounts.{name}");
            let is_whole = refused.len() == refusals.places.len();
            if let Some((_, refusal)) = refused.first().filter(|_| is_whole) {
                refusals.entries.push((key, refusal.clone()));
                continue;
            }
            for (runtime, refusal) in refused {
                if runtime != RuntimeId::Host || account.has_host_route {
                    partial.push((format!("{key} on {}", runtime.as_str()), refusal));
                }
            }
            for image in refusals.images.get(name).into_iter().flatten() {
                let image = &self.pools.of(RuntimeId::Tart, Some(image)).image;
                partial.push((format!("{key} on image {image}"), Refusal::outside_image()));
            }
        }
        if !refusals.strict.is_empty() {
            for pool in &widened {
                let reason = pool.widened.as_deref().unwrap_or_default();
                refusals.entries.push((pool.container_key(), Refusal::widened(reason)));
            }
            let docker = docker.map(|refusal| ("docker".to_owned(), refusal));
            let hyperv = hyperv.map(|refusal| ("hyperv".to_owned(), refusal));
            refusals.entries.extend(docker.into_iter().chain(hyperv));
        }
        refusals.widened = widened.into_iter().filter_map(|pool| pool.name.clone()).collect();
        refusals.entries.extend(partial);
        refusals
    }

    /// The runtimes on which some runner stays outside its guests.
    #[must_use]
    pub fn outside_runtimes(&self) -> BTreeSet<RuntimeId> {
        let has_accounts = self.accounts.iter().any(AccountSettings::needs_outside_runner);
        let used = self.pools.runtimes().filter(|_| has_accounts);
        used.filter(|runtime| self.serves_outside(*runtime)).collect()
    }

    fn serves_outside(&self, runtime: RuntimeId) -> bool {
        self.pairings.serves_on(ForgeId::Bitbucket, runtime, self.os)
    }

    /// The Tart images whose VMs would run another system than a Bitbucket runner of `account` is made for. A VM is Linux
    /// by what Tart says of it or by the name of its image or base, and macOS by the name of its base. Of any other image
    /// the labels are believed, and each VM is asked once it runs.
    fn images_of_another_system(&self, account: &AccountSettings, systems: &Systems) -> BTreeSet<String> {
        let own = account.account.labels.as_deref().unwrap_or_default();
        let is_other = |pool: &&Pool| {
            let runner = bitbucket_guest_platform(&[&*pool.labels, own].concat());
            match systems.of(&pool.image).or(pool.named_system) {
                Some(HostOs::Linux) => runner == "macos",
                Some(_) => runner != "macos",
                None => false,
            }
        };
        let images = self.pools.on(RuntimeId::Tart).filter(is_other);
        images
            .map(|pool| pool.vm_name().unwrap_or_default().to_owned())
            .collect()
    }

    /// Whether every Tart image is one of `images`, of which there are some.
    fn has_no_other(&self, images: &BTreeSet<String>) -> bool {
        !images.is_empty() && self.pools.on(RuntimeId::Tart).count() == images.len()
    }

    /// Where among `places` an account gets no runner whose credential no guest may hold, when it gets no VM of `images`.
    /// Strict starts nothing on the runtimes in `closed`, whichever account asks.
    fn refuse_outside_runner(
        &self,
        places: &[RuntimeId],
        closed: &BTreeSet<RuntimeId>,
        images: &BTreeSet<String>,
    ) -> Vec<(RuntimeId, Refusal)> {
        let (pairings, os) = (&self.pairings, self.os);
        let mut open: Vec<_> = places.iter().filter(|on| !closed.contains(on)).collect();
        open.retain(|on| self.serves_outside(**on));
        let refusal = match open.as_slice() {
            [] => Refusal::outside_nowhere(pairings, os),
            [RuntimeId::Tart] if self.has_no_other(images) => Refusal::outside_image(),
            _ => return vec![(RuntimeId::Host, Refusal::outside_on_host(pairings, os))],
        };
        places.iter().map(|on| (*on, refusal.clone())).collect()
    }
}

/// Where among `places` a strict account gets no runner for what its server is. `has_container` when strict starts
/// containers in this fleet.
fn refuse_account(
    account: &AccountSettings,
    one_job: OneJob,
    has_container: bool,
    places: &[RuntimeId],
) -> Vec<(RuntimeId, Refusal)> {
    let everywhere = |refusal: Refusal| places.iter().map(|on| (*on, refusal.clone())).collect();
    let private = account.private_server.as_deref().map(Refusal::private_server);
    match private {
        // The machine itself reaches such a server.
        Some(refusal) if !account.has_host_route => return everywhere(refusal),
        _ => {}
    }
    let is_held = one_job == OneJob::Held;
    // Only a strict container hides the credential, and there is none for this account.
    if !is_held && (!has_container || private.is_some()) {
        return everywhere(Refusal::server(one_job));
    }
    let refusal = |on: &RuntimeId| match on {
        RuntimeId::Host => (!is_held).then(|| Refusal::beside_container(one_job, false)),
        RuntimeId::Tart if !is_held => Some(Refusal::beside_container(one_job, true)),
        _ => private.clone(),
    };
    places.iter().filter_map(|on| Some((*on, refusal(on)?))).collect()
}

impl Fleet {
    /// What is refused now. An account without a forge gets no runner anyway.
    pub(crate) fn refusals(&self) -> Refusals {
        let forges = self.forges();
        self.parts.settings.refusals_with(&self.systems(), |account| {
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
    use kinhin_domain::BuildKind;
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
            "isolation: strict refuses accounts.main on host; jobs that need strict wait there; isolation: shared \
             lets them run (`kinhin doctor` says why)"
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

    /// `OutsideRunnersOnDockerTests` and `OutsideRunnersConfigTests`
    #[test]
    fn a_runner_that_no_guest_may_hold_needs_a_place_of_its_own() {
        let bucket = "{name: main, forge: bitbucket, scope: acme/api}";
        let refused = |os, build, more| {
            let served = StepPairings::served(build, |_| Some("1".to_owned()));
            let refusals = settings_on(os, bucket, more).serving(served).refusals(|_| OneJob::Held);
            let on = [Docker, Host].into_iter().filter(|on| refusals.refuse("main", *on));
            let entries = refusals.entries.iter().map(|(key, why)| format!("{key}: {why}"));
            (on.collect::<Vec<_>>(), entries.collect::<Vec<_>>())
        };
        let nowhere = |places: &str, remedy: &str| {
            format!(
                "accounts.main: isolation: strict refuses this: strict Bitbucket jobs run only in {places}, and this \
                 fleet has no Tart pool and no Apple container pool that strict allows. {remedy} (docs/isolation.md)"
            )
        };
        let on_linux = "Set isolation: shared to use it here, or run it on a Mac";
        let on_mac = "Give the fleet a Tart pool (a runtimes: section, with tart on), or an Apple container pool without \
                      docker: true or widening flags:, or set isolation: shared to use it";
        // A release serves no Docker, whatever its variables say.
        let released = refused(HostOs::Linux, BuildKind::Release, HOST_ROUTE);
        assert_eq!(
            released,
            (
                vec![Docker, Host],
                vec![nowhere("Tart VMs or Apple containers", on_linux)]
            )
        );
        // On a Mac all containers share one VM.
        for build in [BuildKind::Release, BuildKind::Debug] {
            let (on, entries) = refused(HostOs::MacOs, build, "");
            assert_eq!((on, entries.len()), (vec![Docker, Host], 2), "{entries:?}");
            assert_eq!(entries[0], nowhere("Tart VMs or Apple containers", on_mac));
        }
        // Nobody asked for the machine itself, so nobody is told.
        assert_eq!(refused(HostOs::Linux, BuildKind::Debug, ""), (vec![Host], vec![]));
        let on_host = "accounts.main on host: isolation: strict refuses this: a Bitbucket step on the host runs as the \
                       same user as its runner and can read its OAuth secret; only Tart VMs, Apple containers or Docker \
                       containers keep the runner apart. Route its jobs to a Tart VM, an Apple container or a Docker \
                       container, or set isolation: shared to use this one (at the top level for an account with many \
                       repositories) (docs/isolation.md)";
        assert_eq!(
            refused(HostOs::Linux, BuildKind::Debug, HOST_ROUTE),
            (vec![Host], vec![on_host.to_owned()])
        );
        let (on, entries) = refused(HostOs::Linux, BuildKind::Release, "isolation: shared");
        assert_eq!((on, entries), (vec![], vec![]));
        let trial = StepPairings::served(BuildKind::Debug, |_| Some("1".to_owned()));
        let outside = |os, more| {
            let settings = settings_on(os, bucket, more).serving(trial.clone());
            settings.outside_runtimes().into_iter().collect::<Vec<_>>()
        };
        assert_eq!(outside(HostOs::Linux, ""), [Docker]);
        assert_eq!(outside(HostOs::Linux, "isolation: shared"), []);
        assert_eq!(outside(HostOs::MacOs, ""), []);
    }

    #[test]
    fn an_instance_without_a_known_account_may_serve_any() {
        let near = "{name: near, forge: gitea, scope: a/b, instance: 'https://10.0.0.1'}";
        let settings = settings_on(HostOs::Linux, &format!("{near}, {}", account("git.example.com")), "");
        let refusals = settings.refusals(|_| OneJob::Held);
        let now = kinhin_domain::Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        let record = |account: Option<&str>| VmRecord {
            platform: account.map(str::to_owned),
            runtime: Some(Docker.as_str().to_owned()),
            ..VmRecord::new("kinhin-1", kinhin_domain::VmPhase::Ready, now)
        };
        assert!(refusals.refuse_record(&record(Some("near")), None));
        assert!(!refusals.refuse_record(&record(Some("main")), None));
        assert!(!refusals.refuse_record(&record(Some("gone")), None) && !refusals.refuse_record(&record(None), None));
        assert!(refusals.refuse_all_of("near") && !refusals.refuse_everyone_in(Docker, None));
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
