//! `accounts:`: the forges kinhin runs jobs for.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{AccountName, ForgeId, IsolationMode};

use crate::error::{ConfigError, Result};
use crate::findings::Findings;
use crate::text::{is_word, trim_spaces};
use crate::url::Url;
use crate::value::{isolation, listed};
use crate::written;

/// The most characters of the id that Kinhin Relay gives a machine.
const MAX_MACHINE_ID: usize = 128;

/// One forge, and what kinhin serves on it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Account {
    /// Its name, which its token is stored under.
    pub name: AccountName,
    /// The forge.
    pub forge: ForgeId,
    /// What it covers: a repository, an organization, a group, a cluster or a pool, as the forge names it.
    pub scope: String,
    /// The address of the forge's server, or `None` for the hosted one.
    pub instance: Option<String>,
    /// What selects its runners, on a forge where that is set for each account.
    pub labels: Option<Vec<String>>,
    /// The token may be sent over plain http.
    pub allow_insecure_http: bool,
    /// The GitHub runner scale set, or `None` to register classic runners.
    pub scale_set: Option<ScaleSet>,
    /// The isolation of its runners, or `None` for the fleet's.
    pub isolation: Option<IsolationMode>,
}

/// A GitHub runner scale set.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ScaleSet {
    /// The name, which jobs ask for in `runs-on:`.
    pub name: String,
    /// Its runner group, or `None` for the default one.
    pub runner_group: Option<String>,
}

impl Account {
    /// Whether its scope is one repository, as far as the scope tells.
    #[must_use]
    pub fn is_single_repository(&self) -> bool {
        self.forge.is_single_repository_scope(&self.scope)
    }

    /// Why its token must not be sent to its server, if the way there is plain http that nobody allowed. Plain http shows
    /// the token to the whole network.
    #[must_use]
    pub fn plain_http_problem(&self) -> Option<String> {
        let instance = self.instance.as_deref().filter(|_| is_self_hosted(self.forge))?;
        let is_refused = |url: Url| url.is_http() && !permits(&url, self.allow_insecure_http);
        Url::parse(instance).is_some_and(is_refused).then(|| {
            format!(
                "instance {instance} uses plain http, which sends the access token in cleartext. Use https, or set \
                 allow_insecure_http: true on this account if the network is trusted"
            )
        })
    }

    /// Whether someone on the way to its server can read its token, as `allow_insecure_http` allows.
    #[must_use]
    pub fn sends_token_in_cleartext(&self) -> bool {
        let url = self.instance.as_deref().and_then(Url::parse);
        url.is_some_and(|url| url.is_http() && !permits(&url, false))
    }

    /// Whether several strict runners of this account can share a VM. Each has to be a user of its own there, to take
    /// one job and to be registered beforehand.
    #[must_use]
    pub const fn can_share_strict_vm(&self) -> bool {
        match self.forge {
            ForgeId::GitHub => self.scale_set.is_none(),
            ForgeId::Gitea | ForgeId::Forgejo => true,
            // An instance of Relay has the one runner that Relay sent it.
            ForgeId::GitLab | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket | ForgeId::KinhinRelay => {
                false
            }
        }
    }
}

/// Reads the accounts that are good. What is wrong with the others is noted in `findings`.
pub(crate) fn read(written: &[written::Account], findings: &mut Findings) -> Vec<Account> {
    let mut names = BTreeSet::new();
    let entries = written.iter().enumerate();
    let accounts = entries.map(|(index, entry)| {
        let account = read_one(entry, index, &mut names).map(Some);
        findings.keep(entry, account)
    });
    accounts.flatten().collect()
}

fn read_one(written: &written::Account, index: usize, names: &mut BTreeSet<AccountName>) -> Result<Account> {
    let key = format!("accounts[{index}].name");
    let Some(name) = written.name.as_deref().filter(|name| !name.is_empty()) else {
        invalid!("{key} is required");
    };
    let name = AccountName::new(name).map_err(|error| ConfigError::Invalid(format!("{key} {error}")))?;
    if !names.insert(name.clone()) {
        invalid!("duplicate account name '{name}'");
    }
    let key = format!("account '{name}'");
    let Some(forge) = written.forge.as_deref().and_then(ForgeId::from_raw) else {
        let known = listed(ForgeId::ALL.iter().map(|forge| forge.as_str()));
        invalid!("{key}: forge must be one of {known}");
    };
    let Some(scope) = written.scope.as_deref().filter(|scope| is_scope(forge, scope)) else {
        invalid!("{key}: scope must be {}", scope_hint(forge));
    };
    let mut account = Account {
        name,
        forge,
        scope: scope.to_owned(),
        instance: written.instance.clone(),
        labels: written.labels.clone(),
        allow_insecure_http: written.allow_insecure_http.unwrap_or(false),
        scale_set: None,
        isolation: None,
    };
    check_transport(&account, written.allow_insecure_http.is_some(), &key)?;
    match forge {
        ForgeId::GitHub if written.labels.is_some() => {
            invalid!("{key}: labels select runners with `runs-on:`, which GitHub does not use")
        }
        ForgeId::GitHub => {}
        _ if written.scale_set.is_some() => invalid!("{key}: scale_set is github-only"),
        _ => {}
    }
    check_instance(&account, &key)?;
    check_labels(forge, written.labels.as_deref(), &key)?;
    account.scale_set = read_scale_set(written.scale_set.as_ref(), &key)?;
    account.isolation = isolation(written.isolation.as_deref(), &format!("{key} isolation"))?;
    Ok(account)
}

/// Whether the forge has servers other than a hosted one.
const fn is_self_hosted(forge: ForgeId) -> bool {
    match forge {
        ForgeId::GitLab | ForgeId::Gitea | ForgeId::Forgejo | ForgeId::AzureDevOps | ForgeId::KinhinRelay => true,
        ForgeId::GitHub | ForgeId::Buildkite | ForgeId::Bitbucket => false,
    }
}

/// Whether `scope` is what `forge` calls a scope. It becomes part of the paths kinhin asks for, so `?`, `#`, `%` and
/// `..` may not get through where the forge does not need them.
fn is_scope(forge: ForgeId, scope: &str) -> bool {
    let is_slug = |slug: &str, others: &str| {
        let is_allowed = |c: char| c.is_lowercase() || c.is_numeric() || others.contains(c);
        is_word(slug, is_allowed, is_allowed)
    };
    match forge {
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo => is_repository_or_owner(scope),
        ForgeId::GitLab => scope.split('/').all(|part| !part.is_empty()),
        ForgeId::Buildkite => scope
            .split_once('/')
            .is_some_and(|(organization, cluster)| is_slug(organization, "-") && !trim_spaces(cluster).is_empty()),
        ForgeId::AzureDevOps => !trim_spaces(scope).is_empty(),
        ForgeId::Bitbucket => match scope.split_once('/') {
            Some((workspace, repository)) => is_slug(workspace, "-_.") && is_slug(repository, "-_."),
            None => is_slug(scope, "-_."),
        },
        ForgeId::KinhinRelay => {
            let is_plain = |c: char| c.is_ascii_alphanumeric() || "-_.".contains(c);
            scope.len() <= MAX_MACHINE_ID && is_word(scope, is_plain, is_plain)
        }
    }
}

/// `owner/name` or `owner`.
fn is_repository_or_owner(scope: &str) -> bool {
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || "._-".contains(c);
    let is_name = |part: &str| is_word(part, is_allowed, is_allowed) && !matches!(part, "." | "..");
    let (owner, name) = scope.split_once('/').unwrap_or((scope, scope));
    is_name(owner) && is_name(name)
}

const fn scope_hint(forge: ForgeId) -> &'static str {
    match forge {
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo => "'owner/name' or an org name",
        ForgeId::GitLab => "a GitLab project or group path (e.g. 'group/project')",
        ForgeId::Buildkite => "'org-slug/cluster' (the cluster's name or id)",
        ForgeId::AzureDevOps => "the agent pool's name",
        ForgeId::Bitbucket => "a workspace slug, or 'workspace/repo-slug' for one repository",
        ForgeId::KinhinRelay => "the machine id that `kinhin auth relay` saved",
    }
}

/// Plain http shows the token to the whole network, so an account has to ask for it.
fn check_transport(account: &Account, says_insecure: bool, key: &str) -> Result<()> {
    if !is_self_hosted(account.forge) {
        if says_insecure {
            let forges = ForgeId::ALL.iter().filter(|forge| is_self_hosted(**forge));
            let forges = listed(forges.map(|forge| forge.as_str()));
            invalid!("{key}: allow_insecure_http applies to self-hosted forges ({forges}) only");
        }
        return Ok(());
    }
    match account.plain_http_problem() {
        Some(problem) => invalid!("{key}: {problem}"),
        None => Ok(()),
    }
}

/// Whether a token may be sent to `url`.
fn permits(url: &Url, allow_insecure_http: bool) -> bool {
    // What runs on this machine is not on the network.
    let is_local = url.is_loopback() || url.host.to_lowercase().ends_with(".localhost");
    url.is_https() || url.is_http() && (allow_insecure_http || is_local)
}

fn check_instance(account: &Account, key: &str) -> Result<()> {
    let forge = account.forge;
    let instance = account.instance.as_deref();
    let has_instance = instance.is_some_and(|instance| !instance.is_empty());
    let has_part = |url: &Url, part: &str| url.path.split('/').any(|other| other == part);
    let is_base = |is_path_good: &dyn Fn(&Url) -> bool| {
        let url = instance.and_then(Url::parse);
        url.is_some_and(|url| permits(&url, account.allow_insecure_http) && url.is_plain() && is_path_good(&url))
    };
    match forge {
        ForgeId::GitHub if has_instance && !is_base(&|url| !has_part(url, "api")) => invalid!(
            "{key}: instance must be a base URL like https://github.example.com or https://SUB.ghe.com (no /api path)"
        ),
        ForgeId::GitLab if instance.is_some() && !is_base(&|url| !has_part(url, "api")) => {
            invalid!("{key}: instance must be a URL like https://gitlab.example.com (no /api)")
        }
        ForgeId::Gitea | ForgeId::Forgejo if !has_instance => {
            invalid!("{key}: instance is required (e.g. https://gitea.example.com)")
        }
        ForgeId::Gitea | ForgeId::Forgejo if !is_base(&|url| matches!(url.path, "" | "/")) => {
            invalid!("{key}: instance must be a base URL like https://gitea.example.com (no path)")
        }
        ForgeId::AzureDevOps if !has_instance => {
            invalid!("{key}: instance is required (the organization URL, e.g. https://dev.azure.com/acme)")
        }
        ForgeId::AzureDevOps if !is_base(&|url| !has_part(url, "_apis")) => {
            invalid!("{key}: instance must be an organization URL like https://dev.azure.com/acme")
        }
        ForgeId::KinhinRelay if instance.is_some() && !is_base(&|url| matches!(url.path, "" | "/")) => {
            invalid!("{key}: instance must be a Kinhin Relay server URL like https://relay.kinhin.dev (no path)")
        }
        ForgeId::Buildkite | ForgeId::Bitbucket if instance.is_some() => {
            invalid!("{key}: {} is hosted only; remove instance", forge.display_name())
        }
        _ => Ok(()),
    }
}

fn check_labels(forge: ForgeId, labels: Option<&[String]>, key: &str) -> Result<()> {
    let Some(labels) = labels else { return Ok(()) };
    match forge {
        // Relay chooses the machine, and says in which pool a job runs.
        ForgeId::KinhinRelay => invalid!("{key}: labels do not apply to Kinhin Relay; remove labels"),
        ForgeId::Buildkite if labels.is_empty() || !labels.iter().all(|label| is_agent_tag(label)) => {
            invalid!("{key}: labels must be agent tags like 'queue=kinhin' (key=value)")
        }
        ForgeId::AzureDevOps if labels.is_empty() || !labels.iter().all(|label| is_capability(label)) => {
            invalid!("{key}: labels must be agent capabilities like 'kinhin' or 'xcode=16' (letters, digits and _)")
        }
        _ if labels.is_empty() => invalid!("{key}: labels must be non-empty when present"),
        ForgeId::Bitbucket if labels.iter().any(|label| is_bitbucket_label(label)) => invalid!(
            "{key}: labels are extra runs-on selectors; 'self.hosted', 'macos' and 'linux.shell' are added \
             automatically"
        ),
        _ => Ok(()),
    }
}

/// `key=value`.
fn is_agent_tag(label: &str) -> bool {
    label
        .split_once('=')
        .is_some_and(|(key, _)| !trim_spaces(key).is_empty())
}

/// `name` or `name=value`. The agent finds it in an environment variable of that name.
fn is_capability(label: &str) -> bool {
    let (name, value) = label.split_once('=').unwrap_or((label, ""));
    let is_first = |c: char| c.is_ascii_alphabetic() || c == '_';
    is_word(name, is_first, |c| is_first(c) || c.is_ascii_digit()) && !value.contains(char::is_control)
}

/// Whether kinhin adds this label to every Bitbucket runner that needs it.
fn is_bitbucket_label(label: &str) -> bool {
    matches!(label, "self.hosted" | "macos" | "linux.shell")
}

fn read_scale_set(written: Option<&BTreeMap<String, String>>, key: &str) -> Result<Option<ScaleSet>> {
    let Some(written) = written.filter(|written| !written.is_empty()) else {
        return Ok(None);
    };
    let Some(name) = written.get("name").filter(|name| !name.is_empty()) else {
        invalid!("{key}: scale_set.name is required");
    };
    if !is_repository_or_owner(name) {
        invalid!("{key}: scale_set.name '{name}' is not a valid runs-on label");
    }
    let runner_group = written.get("runner_group");
    if runner_group.is_some_and(String::is_empty) {
        invalid!("{key}: scale_set.runner_group must not be empty");
    }
    Ok(Some(ScaleSet {
        name: name.clone(),
        runner_group: runner_group.cloned(),
    }))
}
