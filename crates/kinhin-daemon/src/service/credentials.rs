//! The stored tokens. One goes in and never comes out: no answer, error or line of the log has it.

use kinhin_core::credentials::{self, CredentialError, CredentialStore};
use kinhin_domain::{AccountName, ForgeId, Redactor, Secret};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{self, CredentialSetReply, CredentialState, CredentialStatusReply, StoredCredential};

use super::{Fleet, Launch, Service};
use crate::doctor::TokenState;
use crate::{Answer, Refusal, TokenOwner, Workshop};

impl TokenOwner {
    pub(super) fn account(&self) -> credentials::Account {
        match self {
            Self::Account { forge, name } => credentials::Account::forge(*forge, name),
            Self::Webhook(name) => credentials::Account::alerts(name),
        }
    }

    /// The forge and the name of the account, or the webhook, as the methods about tokens have them.
    pub(crate) fn on_the_wire(&self) -> (Option<rpc::ForgeId>, Option<String>, Option<String>) {
        match self {
            Self::Account { forge, name } => (
                Some(rpc::ForgeId::from(forge.as_str().to_owned())),
                Some(name.to_string()),
                None,
            ),
            Self::Webhook(name) => (None, None, Some(name.clone())),
        }
    }
}

/// `token` as it was meant, or why it cannot be one.
pub(super) fn usable(token: &SecretText) -> Result<Secret<String>, Refusal> {
    let token = token.expose().trim();
    if token.is_empty() {
        return Err(Refusal::new("no token given"));
    }
    // It goes into the header of a request.
    if token.contains(|letter: char| letter.is_whitespace() || letter.is_control()) {
        return Err(Refusal::new(
            "the token has a space or a line break in it. Copy it again",
        ));
    }
    Ok(Secret::new(token.to_owned()))
}

/// `state` and its reason.
pub(super) fn on_the_wire(state: TokenState) -> (CredentialState, Option<String>) {
    match state {
        TokenState::Stored => (CredentialState::Present, None),
        TokenState::Missing => (CredentialState::Missing, None),
        TokenState::Unreadable(why) => (CredentialState::Locked, Some(why)),
    }
}

impl Service {
    pub(super) async fn credential_status(&self) -> Result<Answer, Refusal> {
        self.look(Workshop::credential_status).await
    }

    /// Stores a token, and gives it to the fleet as `replace_account_token` does. One that is stored but of no use yet is
    /// no error: the answer says why.
    pub(super) async fn set_credential(&self, owner: TokenOwner, token: SecretText) -> Result<Answer, Refusal> {
        let token = usable(&token)?;
        self.workshop.store(&owner, token.clone()).await?;
        let used = match owner {
            TokenOwner::Account { forge, name } => self.use_token(forge, &name, token).await,
            // Each message reads it anew.
            TokenOwner::Webhook(_) => Ok(()),
        };
        let problem = used.err().map(|why| self.workshop.without_secrets(why.reason(), None));
        Answer::with(&CredentialSetReply { problem })
    }

    /// Removes a token. An account that is attached goes on with the one it has until the fleet starts again.
    pub(super) async fn delete_credential(&self, owner: TokenOwner) -> Result<Answer, Refusal> {
        let account = owner.account();
        let delete = move |workshop: &Workshop| workshop.with_store(|store| store.delete(&account));
        self.workshop.away(delete).await.flatten().map(|()| Answer::empty())
    }

    async fn use_token(&self, forge: ForgeId, name: &AccountName, token: Secret<String>) -> Result<(), Refusal> {
        match self.fleet() {
            Fleet::Present(built) => {
                let mut accounts = built.config.accounts.iter();
                // A token without an account waits for one.
                if accounts.any(|account| account.forge == forge && account.name == *name) {
                    built.engine.replace_token(name.as_str(), token).await?;
                }
            }
            Fleet::Missing(_) => self.set_up(Launch::AsConfigured).await??,
        }
        Ok(())
    }
}

impl Workshop {
    /// Stores `token` for `owner`, and returns where it is, as messages call the place. A fleet that runs does not hear
    /// of it.
    ///
    /// # Errors
    /// When it cannot be a token, or was not stored.
    pub async fn store_token(&self, owner: &TokenOwner, token: &SecretText) -> Result<&'static str, Refusal> {
        self.store(owner, usable(token)?).await
    }

    async fn store(&self, owner: &TokenOwner, token: Secret<String>) -> Result<&'static str, Refusal> {
        let account = owner.account();
        let save = move |workshop: &Self| {
            workshop.with_store(|store| store.set(&account, &token).map(|()| store.saved_place()))
        };
        self.away(save).await.flatten()
    }

    /// Opens the store for `work`, which can wait for the system.
    pub(crate) fn with_store<T>(
        &self,
        work: impl FnOnce(&dyn CredentialStore) -> Result<T, CredentialError>,
    ) -> Result<T, Refusal> {
        let done = credentials::open(self.credentials.clone()).and_then(|store| work(&*store));
        done.map_err(|error| Refusal::new(self.redactor.redact(&error.to_string())))
    }

    /// Every token that the config names, and for each forge that of the account that is named like it, which the setup
    /// asks for before there is one.
    fn credential_status(&self) -> CredentialStatusReply {
        let config = self.outline();
        let accounts = config.iter().flat_map(|config| &config.accounts);
        let mut owners: Vec<_> = accounts.map(|account| (account.forge, account.name.clone())).collect();
        for forge in ForgeId::ALL {
            let primary = AccountName::new(forge.as_str()).map(|name| (*forge, name));
            owners.extend(primary.ok().filter(|primary| !owners.contains(primary)));
        }
        let owners = owners
            .into_iter()
            .map(|(forge, name)| TokenOwner::Account { forge, name });
        let webhooks = config.iter().flat_map(|config| &config.alerts.webhooks);
        let mut names: Vec<_> = webhooks
            .filter_map(|webhook| webhook.headers_keychain.clone())
            .collect();
        names.sort();
        names.dedup();
        let owners = owners.chain(names.into_iter().map(TokenOwner::Webhook));
        let credential = |owner: TokenOwner| {
            let (state, problem) = on_the_wire(self.token_state(&owner.account()));
            let (forge, name, webhook) = owner.on_the_wire();
            StoredCredential {
                forge,
                name,
                problem,
                state,
                webhook,
            }
        };
        CredentialStatusReply {
            credentials: owners.map(credential).collect(),
            place: self.credentials.place().to_owned(),
        }
    }
}
