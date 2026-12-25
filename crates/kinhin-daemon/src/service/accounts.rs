//! What `kinhin auth` does by itself: the accounts of the config file and their tokens. `AuthEnvironment.swift`.

use std::path::PathBuf;

use kinhin_config::{Account, Config, Edit, EntryList};
#[cfg(unix)]
use kinhin_core::credentials::encryption::{self, KeyPlace};
use kinhin_core::credentials::{self, Repaired};
use kinhin_schema::rpc::{ConfigEditReplyOutcome, CredentialState, DoctorReplyAuth};

use super::credentials::on_the_wire;
use super::probe::values;
use crate::doctor::auth;
use crate::workshop::ChangeError;
use crate::{ConfigChange, Refusal, SetupError, TokenOwner, Workshop};

/// An account of the config and whether its token is there. Never the token.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AccountToken {
    /// The account.
    pub account: Account,
    /// Whether its token is stored.
    pub state: CredentialState,
    /// Why nobody can tell.
    pub problem: Option<String>,
}

/// Where the key is that the file with the tokens is encrypted with from now on.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TokenKey {
    /// Sealed to this machine and user by `systemd-creds`.
    Sealed,
    /// In this file.
    File(PathBuf),
}

impl TokenOwner {
    /// Whom the token of `account` belongs to.
    #[must_use]
    pub fn of(account: &Account) -> Self {
        Self::Account {
            forge: account.forge,
            name: account.name.clone(),
        }
    }
}

impl Workshop {
    /// What there is to know from the config file, and why it does not load when it does not. Without a file there is
    /// neither.
    pub async fn outlined(&self) -> (Option<Config>, Option<String>) {
        let read = |workshop: &Self| match workshop.config() {
            Ok(config) => (Some(config), None),
            Err(SetupError::NoConfig(_)) => (None, None),
            Err(error) => {
                let problem = workshop.without_secrets(&error.to_string(), None);
                (workshop.outline(), Some(problem))
            }
        };
        // Reading it cannot break down.
        self.away(read).await.unwrap_or_default()
    }

    /// Adds `account` to the config file, which has to be there. Only its name, forge, scope and server are written. A
    /// daemon that runs does not hear of it.
    ///
    /// # Errors
    /// When there is one with its name, or the file would not load with it. Nothing is changed then.
    pub async fn add_account(&self, account: &Account) -> Result<(), Refusal> {
        self.edit_config(Edit::Add {
            list: EntryList::Accounts,
            name: account.name.to_string(),
            values: values(account),
        })
        .await
    }

    /// Removes the account `name` from the config file. Its token stays.
    ///
    /// # Errors
    /// When there is none, or the file would not load without it. Nothing is changed then.
    pub async fn remove_account(&self, name: &str) -> Result<(), Refusal> {
        self.edit_config(Edit::Remove {
            list: EntryList::Accounts,
            name: name.to_owned(),
        })
        .await
    }

    /// Makes `edit` in the config file, which has to be there. A daemon that runs does not hear of it.
    ///
    /// # Errors
    /// When it cannot be made, or the file would not load with it. Nothing is changed then.
    pub async fn edit_config(&self, edit: Edit) -> Result<(), Refusal> {
        self.edit_config_at_once(vec![edit]).await
    }

    /// Makes all `edits`, or none of them. As [`edit_config`](Self::edit_config).
    ///
    /// # Errors
    /// As for that.
    pub async fn edit_config_at_once(&self, edits: Vec<Edit>) -> Result<(), Refusal> {
        let change = move |workshop: &Self| {
            // Without a file `change_config` would make one.
            let changed = workshop.config_bytes().map_err(ChangeError::from).and_then(|_| {
                let revision = workshop.config_revision();
                workshop.change_config(&revision, &ConfigChange::Edits(edits))
            });
            let outcome = changed.map_err(|error| Refusal::new(workshop.without_secrets(&error.to_string(), None)));
            outcome.and_then(|outcome| saved(&outcome))
        };
        self.away(change).await.flatten()
    }

    /// Whether a token is stored for `owner`.
    ///
    /// # Errors
    /// When there may be one, but it cannot be read.
    pub async fn has_token(&self, owner: &TokenOwner) -> Result<bool, Refusal> {
        let account = owner.account();
        let look = move |workshop: &Self| workshop.with_store(|store| store.get(&account));
        self.away(look).await.flatten().map(|token| token.is_some())
    }

    /// Removes the token of `owner`. One that is not there is no error. A fleet that runs does not hear of it.
    ///
    /// # Errors
    /// When it may still be there.
    pub async fn remove_token(&self, owner: &TokenOwner) -> Result<(), Refusal> {
        let account = owner.account();
        let delete = move |workshop: &Self| workshop.with_store(|store| store.delete(&account));
        self.away(delete).await.flatten()
    }

    /// `accounts`, each with the state of its token.
    ///
    /// # Errors
    /// When looking breaks down.
    pub async fn account_tokens(&self, accounts: Vec<Account>) -> Result<Vec<AccountToken>, Refusal> {
        let look = move |workshop: &Self| {
            let row = |account: Account| {
                let (state, problem) = on_the_wire(workshop.token_state(&TokenOwner::of(&account).account()));
                AccountToken {
                    account,
                    state,
                    problem,
                }
            };
            accounts.into_iter().map(row).collect()
        };
        self.away(look).await
    }

    /// The part of the doctor's document about tokens. It asks no forge. `AuthStatusReporter.report`.
    ///
    /// # Errors
    /// When looking breaks down.
    pub async fn token_report(&self, config: Option<Config>) -> Result<DoctorReplyAuth, Refusal> {
        let look = move |workshop: &Self| auth(config.as_ref(), &workshop.examine_tokens(config.as_ref()));
        self.away(look).await
    }

    /// Lets `account` connect to its forge with the token that is stored for it, as the engine does.
    ///
    /// # Errors
    /// Why it cannot, without anything secret.
    pub async fn check_token(&self, account: &Account) -> Result<(), Refusal> {
        let token = self.stored_token(account.forge, &account.name).await?;
        let connected = self.connect_alone(account, token).await;
        connected.map_err(|why| Refusal::new(self.without_secrets(why.refusal.reason(), None)))
    }

    /// Reads every stored token, where the system can ask the user for access also with that question.
    ///
    /// # Errors
    /// When the store cannot be listed.
    pub async fn repair_tokens(&self) -> Result<Vec<Repaired>, Refusal> {
        let repair = |workshop: &Self| workshop.with_store(|store| store.repair());
        let repaired = self.away(repair).await.flatten();
        repaired.map_err(|why| Refusal::new(format!("could not list the stored tokens: {}", why.reason())))
    }

    /// Reads every stored token without a question to the user, as a daemon does.
    ///
    /// # Errors
    /// When the store cannot be listed.
    pub async fn verify_tokens(&self) -> Result<Vec<Repaired>, Refusal> {
        let verify = |workshop: &Self| workshop.with_store(|store| store.verify());
        self.away(verify).await.flatten()
    }

    /// Whether tokens are kept in a file that is not encrypted, and that kinhin could encrypt.
    pub async fn offers_encryption(&self) -> bool {
        let look = |workshop: &Self| offers_encryption(&workshop.credentials);
        self.away(look).await.unwrap_or_default()
    }

    /// Makes a key for the file with the tokens. The next token that is stored encrypts the whole file.
    ///
    /// # Errors
    /// When no key can be kept.
    pub async fn encrypt_tokens(&self) -> Result<TokenKey, Refusal> {
        let make = |workshop: &Self| encrypt(&workshop.credentials);
        self.away(make).await.flatten()
    }
}

/// The daemon and other commands can write the file too.
pub(crate) fn saved(outcome: &ConfigEditReplyOutcome) -> Result<(), Refusal> {
    match outcome {
        ConfigEditReplyOutcome::Conflict => Err(conflict()),
        ConfigEditReplyOutcome::Saved | ConfigEditReplyOutcome::Unchanged | ConfigEditReplyOutcome::Unknown(_) => {
            Ok(())
        }
    }
}

pub(super) fn conflict() -> Refusal {
    Refusal::new("config.yaml was changed by someone else at the same moment, so nothing was saved. Try again")
}

#[cfg(unix)]
pub(super) fn offers_encryption(settings: &credentials::Settings) -> bool {
    encryption::should_offer(settings)
}

/// The Credential Manager of Windows encrypts by itself.
#[cfg(windows)]
pub(super) const fn offers_encryption(_settings: &credentials::Settings) -> bool {
    false
}

#[cfg(unix)]
fn encrypt(settings: &credentials::Settings) -> Result<TokenKey, Refusal> {
    encryption::turn_on(settings).map(TokenKey::from).map_err(Refusal::from)
}

#[cfg(unix)]
impl From<KeyPlace> for TokenKey {
    fn from(place: KeyPlace) -> Self {
        match place {
            KeyPlace::Sealed => Self::Sealed,
            KeyPlace::File(path) => Self::File(path),
        }
    }
}

#[cfg(windows)]
fn encrypt(_settings: &credentials::Settings) -> Result<TokenKey, Refusal> {
    Err(Refusal::new("the Windows Credential Manager encrypts by itself"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_that_someone_else_changed_is_not_overwritten() {
        assert_eq!(saved(&ConfigEditReplyOutcome::Saved), Ok(()));
        assert_eq!(saved(&ConfigEditReplyOutcome::Unchanged), Ok(()));
        let why = saved(&ConfigEditReplyOutcome::Conflict).unwrap_err();
        assert!(why.reason().contains("nothing was saved"));
    }

    #[cfg(unix)]
    #[test]
    fn a_key_is_sealed_or_in_a_file() {
        assert_eq!(TokenKey::from(KeyPlace::Sealed), TokenKey::Sealed);
        let path = PathBuf::from("token-key");
        assert_eq!(TokenKey::from(KeyPlace::File(path.clone())), TokenKey::File(path));
    }
}
