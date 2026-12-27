//! Moving a config to another machine: its header, and what an import has to tell the user. `ConfigTransfer.swift`.
//!
//! An imported config is as good as code: it names servers that get tokens, scripts that run and how far jobs are kept
//! from the machine. So [`review`] lists each such setting, and [`redirected_tokens`] the tokens that would go somewhere
//! else.

use kinhin_domain::{ForgeId, HostOs, IsolationMode, RuntimeId};

use crate::accounts::Account;
use crate::config::Config;
use crate::containers::Container;
use crate::storage::Storage;
use crate::tasks::TaskIsolation;
use crate::text::trim_spaces;
use crate::url::Url;

/// What each line starts with that an export puts above the config, and that an import removes.
const HEADER: &str = "# kinhin export: ";

/// `text` with `lines` above it, in the place of those that an earlier export put there.
#[must_use]
pub fn with_export_header(text: &str, lines: &[&str]) -> String {
    let mut whole: Vec<_> = lines.iter().map(|line| format!("{HEADER}{line}")).collect();
    whole.push(without_export_header(text).to_owned());
    whole.join("\n")
}

/// `text` without the lines that an export put above it.
#[must_use]
pub fn without_export_header(text: &str) -> &str {
    let mut rest = text;
    while rest.starts_with(HEADER) {
        rest = rest.split_once('\n').map_or("", |(_, rest)| rest);
    }
    rest
}

/// The settings of `config` that run code, name a server, or choose what runs on a machine with `os` and how, as
/// `key = value`. Each is one line, whatever the value holds. The address of a webhook can be a secret, so mask them
/// before they are shown.
#[must_use]
pub fn review(config: &Config, os: HostOs) -> Vec<String> {
    let mut found = Findings(Vec::new());
    found.add_trust(config, os);
    found.add_servers(config);
    found.add_images(config);
    found.add_containers(config);
    found.add_folders(config);
    found.0
}

/// Warns about each account whose token would go to another server than with `current`, the config that is replaced.
/// Tokens are found by the forge and the name of the account alone, so a config that takes over a name gets its token.
/// `may_have_token` says whether there is one for an account, or nobody can tell.
#[must_use]
pub fn redirected_tokens(
    incoming: &Config,
    current: Option<&Config>,
    os: HostOs,
    may_have_token: impl Fn(&Account) -> bool,
) -> Vec<String> {
    let noun = os.noun();
    let warning = |account: &Account| {
        let (name, server) = (&account.name, server(account));
        let mut accounts = current.iter().flat_map(|config| &config.accounts);
        let before = accounts.find(|before| before.name == *name && before.forge == account.forge);
        if let Some(before) = before.map(self::server) {
            return (before != server).then(|| {
                format!(
                    "account {name} changes server from {before} to {server}: its token on this {noun} would be sent to \
                     {server}"
                )
            });
        }
        // There is nothing to compare with, but a token that outlived its account.
        (account.instance.is_some() && may_have_token(account)).then(|| {
            format!("account {name}: the token this {noun} already stores under that name would be sent to {server}")
        })
    };
    incoming.accounts.iter().filter_map(warning).collect()
}

/// The server of `account`, always spelled the same: small letters, no usual port, no slash at the end.
fn server(account: &Account) -> String {
    let Some(instance) = &account.instance else {
        let usual = match account.forge {
            ForgeId::GitHub => "https://github.com",
            ForgeId::GitLab => "https://gitlab.com",
            ForgeId::KinhinRelay => "https://relay.kinhin.dev",
            ForgeId::Gitea | ForgeId::Forgejo | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket => {
                account.forge.display_name()
            }
        };
        return usual.to_owned();
    };
    let instance = instance.trim_end_matches('/');
    let (scheme, rest) = instance.split_once("://").unwrap_or(("", instance));
    let (scheme, rest) = (scheme.to_lowercase(), rest.to_owned());
    let (host, path) = rest.split_at(rest.find('/').unwrap_or(rest.len()));
    let host = host.to_lowercase();
    let usual_port = if scheme == "http" { ":80" } else { ":443" };
    let host = host.strip_suffix(usual_port).unwrap_or(&host);
    format!("{scheme}://{host}{path}")
}

struct Findings(Vec<String>);

impl Findings {
    fn add(&mut self, key: &str, value: &str) {
        let is_break = |letter: char| matches!(letter, '\n'..='\r' | '\u{85}' | '\u{2028}' | '\u{2029}');
        let line = format!("{key} = {value}");
        let parts: Vec<_> = line.split(is_break).filter(|part| !part.is_empty()).collect();
        // A line break in a value must not make it look like two settings.
        self.0.push(parts.join(" "));
    }

    fn add_some(&mut self, key: &str, value: Option<&str>) {
        if let Some(value) = value.filter(|value| !trim_spaces(value).is_empty()) {
            self.add(key, value);
        }
    }

    fn add_isolation(&mut self, key: &str, mode: Option<IsolationMode>) {
        if let Some(mode) = mode.filter(|mode| *mode != IsolationMode::Strict) {
            self.add(key, mode.as_str());
        }
    }

    /// Where tokens go, and how far jobs are kept from the machine.
    fn add_trust(&mut self, config: &Config, os: HostOs) {
        for account in &config.accounts {
            let key = format!("accounts.{}", account.name);
            self.add_some(&format!("{key}.instance"), account.instance.as_deref());
            if account.allow_insecure_http {
                self.add(&format!("{key}.allow_insecure_http"), "true");
            }
            self.add_isolation(&format!("{key}.isolation"), account.isolation);
        }
        self.add_isolation("isolation", config.fleet.isolation);
        if config.guest.runner_user_sudo {
            self.add("runner_user_sudo", "true");
        }
        for project in &config.projects {
            let key = format!("projects.{}", project.pattern);
            self.add_isolation(&format!("{key}.isolation"), project.isolation);
            if project.share_cache {
                self.add(&format!("{key}.share_cache"), "true");
            }
        }
        for route in config.runtimes.iter().flat_map(|runtimes| &runtimes.routes) {
            let key = format!("runtimes.routes.{}", route.pattern);
            if route.runtime == RuntimeId::Host {
                let noun = os.noun();
                let text = format!("host, consent: true (its jobs run unisolated on this {noun}, as you)");
                self.add(&key, &text);
            }
            self.add_isolation(&format!("{key}.isolation"), route.isolation);
        }
        for task in config
            .tasks
            .iter()
            .filter(|task| task.isolation != TaskIsolation::Strict)
        {
            self.add(&format!("tasks.{}.isolation", task.name), task.isolation.as_str());
        }
    }

    /// The other servers that get something from kinhin. Swift does not list them.
    fn add_servers(&mut self, config: &Config) {
        for webhook in &config.alerts.webhooks {
            self.add(&format!("alerts.webhooks.{}.url", webhook.name), &webhook.url);
        }
        self.add_some("telemetry.endpoint", config.telemetry.endpoint.as_deref());
        let ollama = config.healing.ollama.as_ref().map(|ollama| ollama.host.as_str());
        let is_elsewhere = |host: &&str| !Url::parse(host).is_some_and(|url| url.is_loopback());
        self.add_some("healing.ollama.host", ollama.filter(is_elsewhere));
    }

    fn add_images(&mut self, config: &Config) {
        let guest = &config.guest;
        self.add_some("tart_path", guest.tart_path.as_deref());
        let scripts = &guest.tart;
        self.add_some("tart.macos.provision_script", scripts.macos_provision_script.as_deref());
        self.add_some("tart.linux.provision_script", scripts.linux_provision_script.as_deref());
        self.add_some("base_image", config.image.base_image.as_deref());
        for image in &config.images {
            let key = format!("images.{}", image.name);
            self.add_some(&format!("{key}.base_image"), image.base_image.as_deref());
            self.add_some(&format!("{key}.provision_script"), image.provision_script.as_deref());
        }
    }

    fn add_containers(&mut self, config: &Config) {
        if let Some(Container {
            section, named_pools, ..
        }) = &config.container
        {
            self.add_some("container.base_image", section.base_image.as_deref());
            self.add_some("container.provision_script", section.provision_script.as_deref());
            self.add_some("container.flags", Some(&section.flags.join(" ")));
            for pool in named_pools {
                let key = format!("container.pools.{}", pool.name.as_deref().unwrap_or_default());
                // A pool takes over what it does not set itself.
                let own = [
                    ("base_image", &pool.base_image, &section.base_image),
                    ("provision_script", &pool.provision_script, &section.provision_script),
                ];
                for (name, value, _) in own.into_iter().filter(|(_, value, shared)| value != shared) {
                    self.add_some(&format!("{key}.{name}"), value.as_deref());
                }
                let flags = (pool.flags != section.flags).then(|| pool.flags.join(" "));
                self.add_some(&format!("{key}.flags"), flags.as_deref());
            }
        }
        if let Some(docker) = &config.docker {
            self.add_some("docker.base_image", docker.base_image.as_deref());
            self.add_some("docker.provision_script", docker.provision_script.as_deref());
        }
    }

    fn add_folders(&mut self, config: &Config) {
        let tasks: Vec<_> = config.tasks.iter().map(|task| task.name.as_str()).collect();
        self.add_some("tasks", Some(&tasks.join(", ")));
        let Storage {
            tart_home,
            container_app_root,
            registry_cache_path,
            toolchain_cache_path,
        } = &config.storage;
        for (key, path) in [
            ("tart_home", tart_home),
            ("container_app_root", container_app_root),
            ("registry_cache_path", registry_cache_path),
            ("toolchain_cache_path", toolchain_cache_path),
        ] {
            self.add_some(key, path.as_deref());
        }
    }
}
