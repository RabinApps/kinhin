//! What `isolation:` at all its levels means for a runner.
//!
//! A forge gives a job to any runner whose labels fit, so a runner has to be ready for the strictest job it could get.

use std::collections::BTreeSet;

use kinhin_domain::{ForgeId, IsolationMode};

use crate::accounts::Account;
use crate::config::Config;
use crate::error::Result;
use crate::images::Image;
use crate::projects::Project;
use crate::value::listed;

impl Config {
    /// The isolation the runners of `account` need. What is not configured is strict. An account with many
    /// repositories can be given the jobs of each, so any project and route can make it stricter and none looser.
    #[must_use]
    pub fn required_isolation(&self, account: &Account) -> IsolationMode {
        let routes = self.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
        let base = account
            .isolation
            .or(self.fleet.isolation)
            .unwrap_or(IsolationMode::Strict);
        // A GitLab path may also be a group.
        if account.is_single_repository() && account.forge != ForgeId::GitLab {
            let workflows = format!("{}@", account.scope.to_lowercase());
            let routes = routes.filter(|route| route.pattern.to_lowercase().starts_with(&workflows));
            let base = self.repository_isolation(&account.scope).unwrap_or(base);
            return strictest(base, routes.filter_map(|route| route.isolation));
        }
        let projects = self.projects.iter().filter_map(|project| project.isolation);
        strictest(base, projects.chain(routes.filter_map(|route| route.isolation)))
    }

    /// What a route or a project says about `repository`.
    fn repository_isolation(&self, repository: &str) -> Option<IsolationMode> {
        let mut routes = self.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
        let route = routes.find(|route| route.pattern.to_lowercase() == repository.to_lowercase());
        let project = || Project::of(&self.projects, repository)?.isolation;
        route.and_then(|route| route.isolation).or_else(project)
    }

    /// Whether some project with `share_cache` has `isolation: none`. Its jobs write the cache itself, which holds programs that
    /// other jobs run; those of a looser mode get a copy, and strict ones get nothing.
    #[must_use]
    pub fn has_writable_shared_cache(&self) -> bool {
        let mode = |project: &Project| self.repository_isolation(&project.pattern).or(self.fleet.isolation);
        let mut projects = self.projects.iter();
        projects.any(|project| project.share_cache && mode(project) == Some(IsolationMode::Off))
    }

    /// The most runners that any instance gets: `runners_per_vm`, or one where a strict runner could get a VM with one that
    /// cannot share it.
    #[must_use]
    pub fn most_runners(&self) -> i64 {
        let mut modes = self.accounts.iter().map(|account| self.required_isolation(account));
        let is_held = modes.any(|mode| mode == IsolationMode::Strict)
            && self.accounts.iter().any(|account| !account.can_share_strict_vm());
        if is_held { 1 } else { self.fleet.runners_per_vm.max(1) }
    }

    /// The accounts whose runners share an instance and can read each other's credentials there: their forge does not keep
    /// them apart, and neither does `runner_sandbox`.
    pub fn exposed_accounts(&self) -> impl Iterator<Item = &Account> {
        let is_shared = self.most_runners() > 1 && !self.guest.runner_sandbox;
        let accounts = self.accounts.iter();
        accounts.filter(move |account| is_shared && !account.forge.has_per_runner_users())
    }

    /// Whether the config has a strict runner. Without accounts, only the fleet says.
    fn has_strict_runner(&self) -> bool {
        let fleet = self.fleet.isolation.unwrap_or(IsolationMode::Strict);
        let mut modes = self.accounts.iter().map(|account| self.required_isolation(account));
        modes.any(|mode| mode == IsolationMode::Strict) || self.accounts.is_empty() && fleet == IsolationMode::Strict
    }

    /// Several runners in one VM must not read each other's credentials. Where a forge cannot keep them apart, sharing
    /// has to be chosen for the whole fleet. A strict fleet need not choose, as its VMs then have one runner each, but
    /// it has to when every account is looser than that.
    pub(crate) fn check_shared_vms(&self) -> Result<()> {
        let runners = self.fleet.runners_per_vm;
        let accepts = matches!(self.fleet.isolation, Some(IsolationMode::Shared | IsolationMode::Off))
            || self.fleet.isolation == Some(IsolationMode::Strict) && self.has_strict_runner();
        if runners == 1 || accepts {
            return Ok(());
        }
        let exposed = || {
            self.accounts
                .iter()
                .filter(|account| !account.forge.has_per_runner_users())
        };
        if let Some(Account { name, .. }) = exposed().next() {
            let forges = listed(exposed().map(|account| account.forge.as_str()).collect::<BTreeSet<_>>());
            invalid!(
                "runners_per_vm is {runners} but account '{name}' ({forges}) does not keep runners apart: runners in \
                 one VM could read each other's credentials. Set runners_per_vm: 1, or accept the sharing with \
                 isolation: shared"
            );
        }
        Ok(())
    }

    /// What `runners_per_vm` does to strict runners, when that may be a surprise.
    pub(crate) fn sharing_notes(&self) -> Vec<String> {
        let runners = self.fleet.runners_per_vm;
        if runners == 1 || !self.has_strict_runner() {
            return Vec::new();
        }
        let holding: Vec<&Account> = self
            .accounts
            .iter()
            .filter(|account| !account.can_share_strict_vm())
            .collect();
        if !holding.is_empty() {
            let names = listed(holding.iter().map(|account| &account.name));
            return vec![format!(
                "runners_per_vm is {runners} but every instance gets one runner: {names} uses a forge or mode that \
                 cannot share a strict VM (GitHub classic runners, Gitea and Forgejo can)"
            )];
        }
        let shared = self.shares_strict_vms().then(|| {
            format!(
                "runners_per_vm is {runners}: that many strict runners share each macOS Tart VM as separate guest users \
                 without sudo, so there is no VM boundary between those jobs: a kernel exploit, or what users share \
                 (remote network, /tmp, the disk), reaches the neighbouring job. Set runners_per_vm: 1 for one job per \
                 VM (docs/isolation.md#several-strict-runners-in-one-vm)"
            )
        });
        let single = [
            (
                self.tart_enabled && self.tart_images().any(Image::is_linux),
                "Linux Tart VMs",
            ),
            (self.enabled_pools().next().is_some(), "Apple containers"),
            (self.enabled_docker().is_some(), "Docker containers"),
        ];
        let single: Vec<&str> = single
            .iter()
            .filter(|(is_there, _)| *is_there)
            .map(|(_, name)| *name)
            .collect();
        let note = (!single.is_empty()).then(|| {
            format!(
                "runners_per_vm is {runners} but strict keeps one runner in each of these: {} \
                 (docs/isolation.md#several-strict-runners-in-one-vm)",
                listed(single)
            )
        });
        shared.into_iter().chain(note).collect()
    }

    /// Whether several strict runners share each VM of a macOS image, as far as the config says. The system in a VM is only known
    /// once Tart was asked.
    #[must_use]
    pub fn shares_strict_vms(&self) -> bool {
        self.fleet.runners_per_vm > 1
            && self.has_strict_runner()
            && self.tart_enabled
            && self.tart_images().any(|image| !image.is_linux())
            && self.accounts.iter().all(Account::can_share_strict_vm)
    }
}

fn strictest(base: IsolationMode, others: impl Iterator<Item = IsolationMode>) -> IsolationMode {
    // They are declared from the strictest to the loosest.
    others.fold(base, Ord::min)
}
