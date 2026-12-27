//! The accounts and their tokens: `AuthStatusReport.swift` and the token rows of the checklist.
//!
//! Unlike Swift's, these texts do not show how a token starts.

use std::collections::BTreeMap;

use kinhin_config::{Account, Config};
use kinhin_domain::ForgeId;
use kinhin_schema::rpc::{
    DoctorReplyAuth, DoctorReplyAuthAccount, DoctorReplyAuthForge, DoctorReplyCheck, DoctorReplyTokenCheck,
};

use super::check;

/// The forges that have a row of their own. Swift's report only has GitHub, Gitea and Forgejo.
pub(crate) const FORGES: &[ForgeId] = ForgeId::ALL;

/// Whether a token is there. Never what it is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum TokenState {
    Stored,
    Missing,
    /// There may be one, but it cannot be read, for this reason.
    Unreadable(String),
}

/// What is stored.
pub(crate) struct TokenFindings {
    /// What messages call the store, such as `the token file`.
    pub(crate) place: &'static str,
    /// What messages call something in it, such as `file entry`.
    pub(crate) item: &'static str,
    /// By the names of the accounts.
    pub(crate) accounts: BTreeMap<String, TokenState>,
    /// By the names of forges without an account: a token that waits for one.
    pub(crate) forges: BTreeMap<&'static str, TokenState>,
    /// By the names that webhooks have for them.
    pub(crate) alerts: BTreeMap<String, TokenState>,
}

impl TokenFindings {
    fn of(&self, account: &Account) -> &TokenState {
        self.accounts.get(account.name.as_str()).unwrap_or(&TokenState::Missing)
    }
}

/// The command that stores the token of `account`.
pub(crate) fn fix(account: &Account) -> String {
    let command = if account.forge == ForgeId::KinhinRelay {
        "relay"
    } else {
        "set"
    };
    format!("kinhin auth {command} --account {}", account.name)
}

/// What the forge of `account` said about its token.
pub(crate) fn probed(account: &Account, said: Result<(), String>) -> DoctorReplyTokenCheck {
    let ok = said.is_ok();
    let works = || {
        let instance = account.instance.as_deref().unwrap_or_default();
        format!("Token works against {} @ {instance}", account.scope)
    };
    DoctorReplyTokenCheck {
        account: account.name.to_string(),
        fix: (!ok).then(|| fix(account)),
        forge: account.forge.as_str().to_owned(),
        message: said.map_or_else(|why| format!("Token check failed: {why}"), |()| works()),
        ok,
    }
}

pub(crate) fn auth(config: Option<&Config>, tokens: &TokenFindings) -> DoctorReplyAuth {
    let configured = config.map_or(&[][..], |config| &config.accounts);
    let accounts: Vec<_> = configured.iter().map(|account| row(account, tokens)).collect();
    DoctorReplyAuth {
        // The loader refuses an account without a scope, so a token is all that can be missing.
        all_good: !accounts.is_empty() && accounts.iter().all(|account| account.stored),
        accounts,
        forges: FORGES
            .iter()
            .map(|forge| forge_row(*forge, configured, tokens))
            .collect(),
    }
}

fn row(account: &Account, tokens: &TokenFindings) -> DoctorReplyAuthAccount {
    let state = tokens.of(account);
    let name = account.name.to_string();
    DoctorReplyAuthAccount {
        detail: match state {
            TokenState::Stored => format!("stored in {} · scope: {}", tokens.place, account.scope),
            TokenState::Missing => format!("no token stored — run: {}", fix(account)),
            TokenState::Unreadable(why) => why.clone(),
        },
        forge: account.forge.as_str().to_owned(),
        instance: account.instance.clone(),
        name,
        scope: account.scope.clone(),
        stored: *state == TokenState::Stored,
    }
}

/// The row of a forge shows the account that is named like it, or else the first one it has.
fn forge_row(forge: ForgeId, accounts: &[Account], tokens: &TokenFindings) -> DoctorReplyAuthForge {
    let of_forge = || accounts.iter().filter(|account| account.forge == forge);
    let named = of_forge().find(|account| account.name.as_str() == forge.as_str());
    let account = named.or_else(|| of_forge().next());
    let id = forge.as_str();
    let state = account.map_or_else(
        || tokens.forges.get(id).unwrap_or(&TokenState::Missing),
        |account| tokens.of(account),
    );
    let place = tokens.place;
    let article = if forge == ForgeId::AzureDevOps { "an" } else { "a" };
    let detail = match (state, account) {
        (TokenState::Unreadable(why), _) => why.clone(),
        (TokenState::Stored, Some(account)) => {
            let instance = account.instance.iter().map(|instance| format!(" @ {instance}"));
            format!(
                "stored in {place} · scope: {}{}",
                account.scope,
                instance.collect::<String>()
            )
        }
        (TokenState::Stored, None) => {
            format!("stored in {place} — add {article} {id} account to config.yaml to use it")
        }
        (TokenState::Missing, Some(account)) => format!("no token stored — run: {}", fix(account)),
        // That command adds the account too.
        (TokenState::Missing, None) if forge == ForgeId::KinhinRelay => {
            "not signed in — run: kinhin auth relay".to_owned()
        }
        (TokenState::Missing, None) => {
            let fix = if forge == ForgeId::GitHub {
                "kinhin auth set"
            } else {
                "kinhin auth set --account NAME"
            };
            format!("no token stored — add {article} {id} account to config.yaml, then run: {fix}")
        }
    };
    DoctorReplyAuthForge {
        configured: account.is_some(),
        detail,
        id: id.to_owned(),
        instance: account.and_then(|account| account.instance.clone()),
        scope: account.map(|account| account.scope.clone()),
        stored: *state == TokenState::Stored,
    }
}

pub(super) fn checks(config: Option<&Config>, tokens: &TokenFindings) -> Vec<DoctorReplyCheck> {
    let accounts = config.into_iter().flat_map(|config| &config.accounts);
    let checks = accounts.map(|account| {
        let name = &account.name;
        let (ok, detail, action) = match tokens.of(account) {
            TokenState::Stored => (
                true,
                format!("stored in {}", tokens.place),
                Some("replace_account_token"),
            ),
            TokenState::Missing => (
                false,
                format!("a token for {} is required ({})", account.scope, fix(account)),
                Some("enter_account_token"),
            ),
            // Another token would be as unreadable.
            TokenState::Unreadable(why) => (false, why.clone(), None),
        };
        let title = format!("{} token stored ({name})", account.forge.display_name());
        check(&format!("account-token-{name}"), &title, ok, detail, action)
    });
    checks.collect()
}
