//! Where the files of a repository come from: the forge of an account that covers it, with that account's token.

use std::sync::Arc;

use kinhin_config::{Account, Config};
use kinhin_domain::Redactor;

use super::plain;
use crate::{Repositories, Workshop};

/// An account, and how its repositories are read, or why they cannot be.
pub(super) struct Source {
    pub(super) account: Account,
    pub(super) reader: Result<Arc<dyn Repositories>, String>,
}

/// Whether the runners of `account` serve `repository`. Another account may see it too, but its jobs never come from there,
/// and one of another server would be asked for a name that is none of its business.
pub(super) fn covers(account: &Account, repository: &str) -> bool {
    let (scope, repository) = (account.scope.to_lowercase(), repository.to_lowercase());
    let below = repository.strip_prefix(&scope);
    below.is_some_and(|below| below.is_empty() || below.starts_with('/'))
}

impl Source {
    /// Whether the account can cover a repository of `owner`.
    pub(super) fn is_of(&self, owner: &str) -> bool {
        let scope = self.account.scope.split('/').next().unwrap_or_default();
        scope.eq_ignore_ascii_case(owner)
    }

    /// `why`, with the name of the account.
    pub(super) fn problem(&self, why: &str) -> String {
        format!("{}: {why}", self.account.name)
    }
}

impl Workshop {
    /// A source for each account of `config`, in its order.
    pub(super) async fn sources(&self, config: &Config) -> Vec<Source> {
        let mut sources = Vec::with_capacity(config.accounts.len());
        for account in &config.accounts {
            sources.push(Source {
                account: account.clone(),
                reader: self.reader_of(account).await,
            });
        }
        sources
    }

    async fn reader_of(&self, account: &Account) -> Result<Arc<dyn Repositories>, String> {
        let token = self.stored_token(account.forge, &account.name).await;
        let token = token.map_err(|why| why.reason().to_owned())?;
        // The forge can repeat it in an error.
        self.redactor.register_secret(token.expose());
        let reader = self.outside.reader(account, token).map_err(|why| self.shown(&why))?;
        let forge = account.forge.display_name();
        reader.ok_or_else(|| format!("kinhin cannot read the files of repositories on {forge}"))
    }

    /// What a forge said, for people.
    pub(super) fn shown(&self, why: &str) -> String {
        plain(&self.redactor.redact(why))
    }
}
