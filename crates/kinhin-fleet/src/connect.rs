//! Connects accounts to their forges. The parts of `ForgeDescriptor` and `AccountConfig` this engine needs.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::Account;
use kinhin_core::credentials::CredentialError;
use kinhin_core::host;
use kinhin_core::os::Os;
use kinhin_domain::{AccountName, Forge, ForgeId, Secret};
use kinhin_forges::azure_devops::{
    AzureDevOpsClient, AzureDevOpsCredentials, AzureDevOpsForge, AzureDevOpsSettings, PoolAdvice,
};
use kinhin_forges::bitbucket::{BitbucketClient, BitbucketCredentials, BitbucketForge, BitbucketSettings};
use kinhin_forges::buildkite::{
    BuildkiteClient, BuildkiteCredentials, BuildkiteForge, BuildkiteSettings, EngineProcess,
};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaForge, GiteaServer, GiteaSettings};
use kinhin_forges::github::{
    GitHubClient, GitHubCredentials, GitHubForge, GitHubSettings, ScaleSetForge, ScaleSetSettings,
};
use kinhin_forges::gitlab::{GitLabClient, GitLabCredentials, GitLabForge, GitLabSettings};
use kinhin_forges::relay::{self, Disk, FleetFacts, RelayCredentials, RelayForge, RelayForgeSettings, RelayServer};
use kinhin_forges::{ForgeHttp, Services};
use tokio::task::spawn_blocking;

use crate::error::ConnectError;
use crate::parts::ForgeConnector;
use crate::settings::{AccountSettings, Settings};

/// What Swift asks the queue about when an account names no labels: the default label of Gitea's own macOS runner.
const DEFAULT_LABEL: &str = "macos:host";

/// Where the tokens of the accounts are stored.
pub trait TokenSource: Send + Sync {
    /// The token of the account `name` on `forge`; `None` when none is stored. It may block for as long as
    /// [the store](kinhin_core::credentials) does, so call it off the async threads.
    ///
    /// # Errors
    /// When the store cannot be read.
    fn token(&self, forge: ForgeId, name: &AccountName) -> Result<Option<Secret<String>>, CredentialError>;

    /// Stores another token for the account `name` on `forge`, which the forge gave it in place of the one it had. It may
    /// block like [`token`](Self::token).
    ///
    /// # Errors
    /// When it was not stored. The old one is still there then.
    fn replace(&self, forge: ForgeId, name: &AccountName, token: &Secret<String>) -> Result<(), CredentialError>;
}

/// Connects accounts over HTTP.
pub struct HttpConnector {
    http: ForgeHttp,
    services: Services,
    tokens: Arc<dyn TokenSource>,
    os: Arc<dyn Os>,
    state_directory: PathBuf,
    /// Which Azure pools it has warned about. A reload connects again.
    advice: Arc<PoolAdvice>,
    /// Where Buildkite and Bitbucket are, for the tests. Each has one address, which no config can change.
    hosted: Option<String>,
}

impl HttpConnector {
    /// Uses one HTTP client for every account. A scale set of GitHub keeps its open session in `state_directory`, the
    /// folder of `fleet.json`.
    ///
    /// # Errors
    /// [`ConnectError`] when the HTTP client cannot be made.
    pub fn new(
        services: Services,
        tokens: Arc<dyn TokenSource>,
        os: Arc<dyn Os>,
        state_directory: PathBuf,
    ) -> Result<Self, ConnectError> {
        let http = ForgeHttp::new(services.clone());
        http.map(|http| Self {
            http,
            services,
            tokens,
            os,
            state_directory,
            advice: Arc::default(),
            hosted: None,
        })
        .map_err(ConnectError::from)
    }

    async fn token(&self, account: &Account) -> Result<Secret<String>, ConnectError> {
        let (tokens, forge, name) = (Arc::clone(&self.tokens), account.forge, account.name.clone());
        let account = account.name.clone();
        match spawn_blocking(move || tokens.token(forge, &name)).await {
            Ok(Ok(Some(token))) => Ok(token),
            Ok(Ok(None)) if forge == ForgeId::KinhinRelay => Err(ConnectError::NotSignedIn(account)),
            Ok(Ok(None)) => Err(ConnectError::NoToken(account)),
            Ok(Err(source)) => Err(ConnectError::UnreadableToken { account, source }),
            Err(source) => Err(ConnectError::TokenReadFailed { account, source }),
        }
    }

    fn warn_about_plain_http(&self, account: &Account, instance: &str) {
        if account.allow_insecure_http && is_readable_on_the_way(instance) {
            let text = format!(
                "account '{}' talks to {instance} over plain http (allow_insecure_http): its access token travels in \
                 cleartext",
                account.name
            );
            self.services.log.warn("engine", &text);
        }
    }
}

#[async_trait]
impl ForgeConnector for HttpConnector {
    async fn connect(
        &self,
        account: &AccountSettings,
        settings: &Settings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let account = &account.account;
        let token = match token {
            Some(token) => token,
            None => self.token(account).await?,
        };
        self.warn_about_plain_http(account, account.instance.as_deref().unwrap_or_default());
        match account.forge {
            ForgeId::Forgejo => self.gitea(GiteaServer::Forgejo, account, settings, token).await,
            ForgeId::GitHub => self.github(account, settings, token).await,
            ForgeId::GitLab => self.gitlab(account, settings, token).await,
            ForgeId::Buildkite => self.buildkite(account, token).await,
            ForgeId::AzureDevOps => self.azure_devops(account, token).await,
            ForgeId::Bitbucket => self.bitbucket(account, settings, token).await,
            ForgeId::Gitea => self.gitea(GiteaServer::Gitea, account, settings, token).await,
            ForgeId::KinhinRelay => self.relay(account, settings, token).await,
        }
    }
}

impl HttpConnector {
    async fn github(
        &self,
        account: &Account,
        settings: &Settings,
        token: Secret<String>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = GitHubCredentials::new(
            token,
            account.scope.clone(),
            account.instance.as_deref().filter(|instance| !instance.is_empty()),
            account.allow_insecure_http,
            &*self.services.redactor,
        );
        let client = credentials.and_then(|it| GitHubClient::new(self.http.clone(), it))?;
        let forge_settings = GitHubSettings {
            account: account.name.clone(),
            labels: settings.fleet_labels.clone(),
            served_labels: settings.all_labels(),
        };
        let forge = GitHubForge::connect(client, forge_settings).await?;
        let Some(set) = &account.scale_set else {
            return Ok(Arc::new(forge));
        };
        let targets = settings.scale_sets(set);
        let names: Vec<_> = targets.iter().map(|target| target.name.as_str()).collect();
        let text = format!(
            "account '{}' listens on scale sets: {} — workflows target one with `runs-on: <name>`",
            account.name,
            names.join(", ")
        );
        self.services.log.info("engine", &text);
        let mut listening = ScaleSetSettings::new(targets, Arc::clone(&self.os), self.state_directory.clone());
        listening.runner_group = set.runner_group.clone().unwrap_or(listening.runner_group);
        Ok(Arc::new(ScaleSetForge::new(forge, listening)))
    }

    async fn gitlab(
        &self,
        account: &Account,
        settings: &Settings,
        token: Secret<String>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = GitLabCredentials::new(
            token,
            account.scope.clone(),
            account.instance.as_deref().filter(|instance| !instance.is_empty()),
            account.allow_insecure_http,
            &*self.services.redactor,
        );
        let client = credentials.and_then(|it| GitLabClient::new(self.http.clone(), it))?;
        let forge_settings = GitLabSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_else(|| settings.fleet_labels.clone()),
            pool_labels: settings.all_labels(),
        };
        Ok(Arc::new(GitLabForge::connect(client, forge_settings).await?))
    }

    async fn buildkite(&self, account: &Account, token: Secret<String>) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = BuildkiteCredentials::new(token, account.scope.clone(), self.hosted.as_deref());
        let client = credentials.and_then(|it| BuildkiteClient::new(self.http.clone(), it))?;
        let forge_settings = BuildkiteSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_else(BuildkiteForge::default_labels),
            engine: EngineProcess {
                host: host::name(),
                pid: std::process::id(),
                is_running: host::has_process,
            },
        };
        Ok(Arc::new(BuildkiteForge::connect(client, forge_settings).await?))
    }

    async fn azure_devops(&self, account: &Account, token: Secret<String>) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = AzureDevOpsCredentials::new(
            token,
            account.scope.clone(),
            account.instance.as_deref().unwrap_or_default(),
            account.allow_insecure_http,
            &*self.services.redactor,
        );
        let client = credentials.and_then(|it| AzureDevOpsClient::new(self.http.clone(), it))?;
        let forge_settings = AzureDevOpsSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_default(),
            advice: Arc::clone(&self.advice),
        };
        Ok(Arc::new(AzureDevOpsForge::connect(client, forge_settings).await?))
    }

    async fn bitbucket(
        &self,
        account: &Account,
        settings: &Settings,
        token: Secret<String>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = BitbucketCredentials::new(token, account.scope.clone(), self.hosted.as_deref());
        let client = credentials.and_then(|it| BitbucketClient::new(self.http.clone(), it))?;
        let forge_settings = BitbucketSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_default(),
            pool_labels: settings.all_labels(),
        };
        Ok(Arc::new(BitbucketForge::connect(client, forge_settings).await?))
    }

    async fn relay(
        &self,
        account: &Account,
        settings: &Settings,
        token: Secret<String>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let redactor = &*self.services.redactor;
        let server = RelayServer::new(account.instance.as_deref(), account.allow_insecure_http, redactor);
        let credentials = server.and_then(|server| RelayCredentials::new(server, &account.scope, token))?;
        let forge = RelayForge::connect(self.http.clone(), credentials, self.relay_settings(account, settings)).await?;
        Ok(Arc::new(forge))
    }

    fn relay_settings(&self, account: &Account, settings: &Settings) -> RelayForgeSettings {
        let (tokens, name) = (Arc::clone(&self.tokens), account.name.clone());
        let (os, folder) = (Arc::clone(&self.os), self.state_directory.clone());
        let pools = settings.relay_pools();
        let takes_other_forges = settings.relays_other_forges(account.name.as_str());
        let host = host::facts();
        RelayForgeSettings {
            account: account.name.clone(),
            version: env!("CARGO_PKG_VERSION").to_owned(),
            facts: Arc::new(move || FleetFacts {
                host,
                pools: pools.clone(),
                runner_version: relay::runner_version(),
                takes_other_forges,
                disk: disk(&*os, &folder),
            }),
            save_token: Arc::new(move |token| {
                let saved = tokens.replace(ForgeId::KinhinRelay, &name, token);
                saved.map_err(|error| error.to_string())
            }),
        }
    }

    async fn gitea(
        &self,
        server: GiteaServer,
        account: &Account,
        settings: &Settings,
        token: Secret<String>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let credentials = GiteaCredentials::new(
            server,
            token,
            account.scope.clone(),
            account.instance.as_deref().unwrap_or_default(),
            account.allow_insecure_http,
            &*self.services.redactor,
        );
        let client = credentials.and_then(|it| GiteaClient::new(self.http.clone(), it))?;
        let forge_settings = GiteaSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_else(|| vec![DEFAULT_LABEL.to_owned()]),
            pool_labels: settings.all_labels(),
            demand_floor: usize::try_from(settings.bounds.min_runners).unwrap_or(0),
        };
        Ok(Arc::new(GiteaForge::connect(client, forge_settings).await?))
    }
}

/// The disk with `folder`, for Kinhin Relay. It does without when it cannot be read.
fn disk(os: &dyn Os, folder: &Path) -> Option<Disk> {
    let space = os.disk_space(folder).ok()?;
    Some(Disk {
        free_mb: space.after_cleanup >> 20,
        total_mb: space.total >> 20,
    })
}

/// Whether a token that is sent to `instance` can be read on its way: plain http, and not to this machine.
fn is_readable_on_the_way(instance: &str) -> bool {
    let Some((_, rest)) = instance
        .split_once("://")
        .filter(|(scheme, _)| scheme.eq_ignore_ascii_case("http"))
    else {
        return false;
    };
    let host = rest.split('/').next().unwrap_or_default().to_lowercase();
    let name = host.rsplit_once(':').map_or(host.as_str(), |(name, _)| name);
    !(name == "localhost" || name == "[::1]" || name.starts_with("127."))
}

#[cfg(test)]
mod tests;
