//! What a forge says to a token, before anything about it is saved. `ForgeConnectionModel.listRepos` and the checks of
//! `TokenHealthCheck.swift`.

use kinhin_config::{Account, Config, Edit, EntryList, LINUX_IMAGE, Setting, edit};
use kinhin_core::credentials;
use kinhin_domain::{AccessProblem, AccountName, CategorizedError, ForgeId, IsolationMode, Redactor, Secret};
use kinhin_fleet::{ConnectError, Settings};
use kinhin_schema::rpc::{ForgeProbeCheck, ForgeProbeCode, ForgeProbeReply};

use super::Service;
use super::credentials::usable;
use crate::doctor::probed;
use crate::{Answer, ProbeTarget, Refusal, Workshop};

/// How many names the answer has. Swift's picker offers as many.
const MOST_NAMES: usize = 300;

/// A config with one account that has nothing else in the way, so that a check only speaks about the account.
const ALONE: &str = "runtimes: {default: docker, tart: {enabled: false}}\n";
/// Every forge takes this for a scope.
const ANY_SCOPE: &str = "any/scope";

impl Service {
    /// Lets the forge list what the token sees, and checks it against the scope if there is one. A token that is of no use
    /// is an answer. Nothing is stored.
    pub(super) async fn probe_forge(&self, target: ProbeTarget) -> Result<Answer, Refusal> {
        let token = match &target.token {
            Some(token) => usable(token),
            None => self.workshop.stored_token(target.forge, &target.name).await,
        };
        let token = match token {
            Ok(token) => token,
            Err(why) => return only_problem(ForgeProbeCode::NoToken, why.reason()),
        };
        // The forge can repeat it in an error.
        self.workshop.redactor.register_secret(token.expose());
        let account = Account {
            name: target.name,
            forge: target.forge,
            scope: target.scope,
            instance: target.instance,
            labels: None,
            allow_insecure_http: target.allow_insecure_http,
            scale_set: None,
            isolation: None,
        };
        let is_insecure = account.plain_http_problem().is_some();
        let list = async {
            // Before anything is sent. The forge's own error does not name the setting that allows it.
            match account.plain_http_problem() {
                Some(why) => Err(why),
                None => self.workshop.outside.repositories(&account, token.clone()).await,
            }
        };
        let (listed, tried, strict_refusal) = tokio::join!(
            list,
            self.workshop.try_token(&account, token.clone()),
            self.workshop.strict_refusal(&account),
        );
        let (check, refused) = tried.unzip();
        let works = check.as_ref().is_some_and(|check| check.ok);
        let code = match refused {
            _ if is_insecure => Some(ForgeProbeCode::InsecureAddress),
            Some(refused) => refused,
            None if listed.is_err() => Some(self.workshop.code_without_scope(&account, token).await),
            None => None,
        };
        let (names, problem) = match listed {
            Ok(None) if check.is_none() => {
                let forge = account.forge.display_name();
                let why = format!("kinhin can only check a {forge} token together with a scope");
                return only_problem(ForgeProbeCode::Other, &why);
            }
            Ok(names) => (names, None),
            // One that may only do its work need not be able to list anything.
            Err(_) if works => (None, None),
            Err(why) => (None, Some(self.workshop.redactor.redact(&why))),
        };
        let visible = names.as_ref().and_then(|names| i64::try_from(names.len()).ok());
        let repositories = names.map(|names| names.into_iter().take(MOST_NAMES).collect());
        Answer::with(&ForgeProbeReply {
            check,
            code,
            problem,
            repositories,
            strict_refusal,
            visible,
        })
    }
}

fn only_problem(code: ForgeProbeCode, why: &str) -> Result<Answer, Refusal> {
    Answer::with(&ForgeProbeReply {
        check: None,
        code: Some(code),
        problem: Some(why.to_owned()),
        repositories: None,
        strict_refusal: None,
        visible: None,
    })
}

/// The code for what kept kinhin from using a token.
const fn code(problem: Option<AccessProblem>) -> ForgeProbeCode {
    match problem {
        Some(AccessProblem::Unreachable) => ForgeProbeCode::Unreachable,
        Some(AccessProblem::TokenRefused) => ForgeProbeCode::TokenRefused,
        Some(AccessProblem::MissingPermission) => ForgeProbeCode::MissingPermission,
        Some(AccessProblem::NotFound) => ForgeProbeCode::NotFound,
        Some(AccessProblem::RateLimited) => ForgeProbeCode::RateLimited,
        Some(AccessProblem::ServerError) => ForgeProbeCode::ServerError,
        None => ForgeProbeCode::Other,
    }
}

/// Why an account could not connect.
pub(super) struct NotConnected {
    pub(super) refusal: Refusal,
    /// What the forge had against the token, if it was asked.
    problem: Option<AccessProblem>,
}

impl From<Refusal> for NotConnected {
    fn from(refusal: Refusal) -> Self {
        Self { refusal, problem: None }
    }
}

impl From<ConnectError> for NotConnected {
    fn from(error: ConnectError) -> Self {
        let problem = error.access_problem();
        Self {
            refusal: error.into(),
            problem,
        }
    }
}

impl Workshop {
    pub(crate) async fn stored_token(&self, forge: ForgeId, name: &AccountName) -> Result<Secret<String>, Refusal> {
        let (account, name) = (credentials::Account::forge(forge, name), name.clone());
        let read = move |workshop: &Self| {
            let token = workshop.with_store(|store| store.get(&account))?;
            token.ok_or_else(|| Refusal::new(format!("no token is stored for the account '{name}'")))
        };
        self.away(read).await.flatten()
    }

    /// Lets `account` connect with `token` as the engine does, and has a code when it cannot. `None` without a scope: there
    /// is nothing to check yet.
    async fn try_token(
        &self,
        account: &Account,
        token: Secret<String>,
    ) -> Option<(ForgeProbeCheck, Option<ForgeProbeCode>)> {
        if account.scope.is_empty() {
            return None;
        }
        let said = self.connect_alone(account, token).await;
        let code = said.as_ref().err().map(|why| code(why.problem));
        let check = probed(account, said.map_err(|why| self.redactor.redact(why.refusal.reason())));
        let check = ForgeProbeCheck {
            message: check.message,
            ok: check.ok,
        };
        Some((check, code))
    }

    /// Why the forge listed nothing for a token whose scope is not chosen yet. The list only fails with a message, so the
    /// account connects once more, with a scope that nobody has. What the forge says about that scope means nothing.
    async fn code_without_scope(&self, account: &Account, token: Secret<String>) -> ForgeProbeCode {
        let mut account = account.clone();
        ANY_SCOPE.clone_into(&mut account.scope);
        let problem = self
            .connect_alone(&account, token)
            .await
            .err()
            .and_then(|why| why.problem);
        code(problem.filter(|problem| *problem != AccessProblem::NotFound))
    }

    pub(super) async fn connect_alone(&self, account: &Account, token: Secret<String>) -> Result<(), NotConnected> {
        let (config, settings) = self.alone(account, IsolationMode::Shared).await?;
        let connector = self.connector(config).await.map_err(Refusal::from)?;
        for account in settings.accounts() {
            connector.connect(account, &settings, Some(token.clone())).await?;
        }
        Ok(())
    }

    /// Why `isolation: strict` would start no runner for `account` on this machine, if it would not. `StrictRefusal`. That
    /// does not depend on the token, nor on the scope, which need not be chosen yet.
    async fn strict_refusal(&self, account: &Account) -> Option<String> {
        let mut account = account.clone();
        if account.scope.is_empty() {
            ANY_SCOPE.clone_into(&mut account.scope);
        }
        // One that cannot be in a config has another problem, which the check names.
        let (_, settings) = self.alone(&account, IsolationMode::Strict).await.ok()?;
        let refused = settings.strict_refusals(|_| false).accounts;
        refused.into_iter().next().map(|account| account.reason)
    }

    /// A config with nothing but `account`, whose runners are isolated as `isolation` says.
    async fn alone(&self, account: &Account, isolation: IsolationMode) -> Result<(Config, Settings), Refusal> {
        // The loader has the rules for scopes and addresses, so it reads the account as if it were in the config file.
        let isolation = isolation.as_str();
        let alone = edit(
            &format!("docker: {{image: {LINUX_IMAGE}}}\nisolation: {isolation}\n{ALONE}"),
            &[Edit::Add {
                list: EntryList::Accounts,
                name: account.name.to_string(),
                values: values(account),
            }],
        );
        let read = move |workshop: &Self| {
            alone
                .map_err(Refusal::from)
                .and_then(|text| Ok(workshop.load(&text)?.config))
                .and_then(|config| {
                    let settings = workshop.fleet_settings(&config, &workshop.outside.resources());
                    settings.map(|settings| (config, settings)).map_err(Refusal::from)
                })
        };
        self.away(read).await.flatten()
    }
}

/// `account` as an entry of the config.
pub(super) fn values(account: &Account) -> Vec<(String, Option<Setting>)> {
    let text = |key: &str, text: &str| (key.to_owned(), Some(Setting::Text(text.to_owned())));
    let instance = account.instance.iter().map(|instance| text("instance", instance));
    // The loader refuses this key, whatever it says, for a forge that has no servers of its own.
    let is_http_allowed = account.allow_insecure_http.then_some(Setting::Flag(true));
    let insecure = is_http_allowed.map(|flag| ("allow_insecure_http".to_owned(), Some(flag)));
    [text("forge", account.forge.as_str()), text("scope", &account.scope)]
        .into_iter()
        .chain(instance)
        .chain(insecure)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_problem_with_a_token_has_its_code() {
        for (problem, expected) in [
            (AccessProblem::Unreachable, "unreachable"),
            (AccessProblem::TokenRefused, "token_refused"),
            (AccessProblem::MissingPermission, "missing_permission"),
            (AccessProblem::NotFound, "not_found"),
            (AccessProblem::RateLimited, "rate_limited"),
            (AccessProblem::ServerError, "server_error"),
        ] {
            assert_eq!(serde_json::to_value(code(Some(problem))).unwrap(), expected);
        }
        assert_eq!(serde_json::to_value(code(None)).unwrap(), "other");
    }
}
