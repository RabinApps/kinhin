//! Connects accounts to Gitea and Forgejo. The parts of `ForgeDescriptor` and `AccountConfig` this engine needs.

use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::Account;
use kinhin_domain::{AccountName, Forge, ForgeId, Secret};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaForge, GiteaServer, GiteaSettings};
use kinhin_forges::{ForgeHttp, Services};

use crate::error::ConnectError;
use crate::parts::ForgeConnector;
use crate::settings::{AccountSettings, Settings};

/// What Swift asks the queue about when an account names no labels: the default label of Gitea's own macOS runner.
const DEFAULT_LABEL: &str = "macos:host";

/// Where the tokens of the accounts are stored.
pub trait TokenSource: Send + Sync {
    /// The token of `account`; `None` when none is stored.
    ///
    /// # Errors
    /// When the store cannot be read.
    fn token(&self, account: &AccountName) -> Result<Option<Secret<String>>, kinhin_core::Error>;
}

/// Connects accounts over HTTP.
pub struct GiteaConnector {
    http: ForgeHttp,
    services: Services,
    tokens: Arc<dyn TokenSource>,
}

impl GiteaConnector {
    /// Uses one HTTP client for every account.
    ///
    /// # Errors
    /// [`ConnectError`] when the HTTP client cannot be made.
    pub fn new(services: Services, tokens: Arc<dyn TokenSource>) -> Result<Self, ConnectError> {
        let http = ForgeHttp::new(services.clone());
        http.map(|http| Self { http, services, tokens })
            .map_err(ConnectError::from)
    }

    fn token(&self, account: &Account) -> Result<Secret<String>, ConnectError> {
        let stored = self.tokens.token(&account.name);
        let unreadable = |source| ConnectError::UnreadableToken {
            account: account.name.clone(),
            source,
        };
        let no_token = || ConnectError::NoToken(account.name.clone());
        stored.map_err(unreadable)?.ok_or_else(no_token)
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
impl ForgeConnector for GiteaConnector {
    async fn connect(
        &self,
        account: &AccountSettings,
        settings: &Settings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let account = &account.account;
        let token = token.map_or_else(|| self.token(account), Ok)?;
        let server = if account.forge == ForgeId::Forgejo {
            GiteaServer::Forgejo
        } else {
            GiteaServer::Gitea
        };
        let instance = account.instance.as_deref().unwrap_or_default();
        self.warn_about_plain_http(account, instance);
        let credentials = GiteaCredentials::new(
            server,
            token,
            account.scope.clone(),
            instance,
            account.allow_insecure_http,
            &*self.services.redactor,
        )?;
        let client = GiteaClient::new(self.http.clone(), credentials)?;
        let forge_settings = GiteaSettings {
            account: account.name.clone(),
            labels: account.labels.clone().unwrap_or_else(|| vec![DEFAULT_LABEL.to_owned()]),
            pool_labels: settings.labels.clone(),
            demand_floor: usize::try_from(settings.bounds.min_runners).unwrap_or(0),
        };
        Ok(Arc::new(GiteaForge::connect(client, forge_settings).await?))
    }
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
