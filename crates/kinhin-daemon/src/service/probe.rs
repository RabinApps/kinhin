//! What a forge says to a token, before anything about it is saved. `ForgeConnectionModel.listRepos` and the checks of
//! `TokenHealthCheck.swift`.

use kinhin_config::{Account, Edit, EntryList, LINUX_IMAGE, Setting, edit};
use kinhin_core::credentials;
use kinhin_domain::{Redactor, Secret};
use kinhin_fleet::Settings;
use kinhin_schema::rpc::{ForgeProbeCheck, ForgeProbeReply};

use super::Service;
use super::credentials::usable;
use crate::doctor::probed;
use crate::{Answer, ProbeTarget, Refusal, Workshop};

/// How many names the answer has. Swift's picker offers as many.
const MOST_NAMES: usize = 300;

/// A config with one account that has nothing else in the way, so that a check only speaks about the account.
const ALONE: &str = "isolation: shared\nruntimes: {default: docker, tart: {enabled: false}}\n";

impl Service {
    /// Lets the forge list what the token sees, and checks it against the scope if there is one. A token that is of no use
    /// is an answer. Nothing is stored.
    pub(super) async fn probe_forge(&self, target: ProbeTarget) -> Result<Answer, Refusal> {
        let token = match &target.token {
            Some(token) => usable(token),
            None => self.stored_token(&target).await,
        };
        let token = match token {
            Ok(token) => token,
            Err(why) => return only_problem(why.reason()),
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
        let outside = &self.workshop.outside;
        let (listed, check) = tokio::join!(
            outside.repositories(&account, token.clone()),
            self.workshop.try_token(&account, token.clone()),
        );
        let works = check.as_ref().is_some_and(|check| check.ok);
        let (names, problem) = match listed {
            Ok(None) if check.is_none() => {
                let forge = account.forge.display_name();
                let why = format!("kinhin can only check a {forge} token together with a scope");
                return only_problem(&why);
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
            problem,
            repositories,
            visible,
        })
    }

    async fn stored_token(&self, target: &ProbeTarget) -> Result<Secret<String>, Refusal> {
        let name = target.name.clone();
        let account = credentials::Account::forge(target.forge, &name);
        let read = move |workshop: &Workshop| {
            let token = workshop.with_store(|store| store.get(&account))?;
            token.ok_or_else(|| Refusal::new(format!("no token is stored for the account '{name}'")))
        };
        self.workshop.away(read).await.flatten()
    }
}

fn only_problem(why: &str) -> Result<Answer, Refusal> {
    Answer::with(&ForgeProbeReply {
        check: None,
        problem: Some(why.to_owned()),
        repositories: None,
        visible: None,
    })
}

impl Workshop {
    /// Lets `account` connect with `token` as the engine does. `None` without a scope: there is nothing to check yet.
    async fn try_token(&self, account: &Account, token: Secret<String>) -> Option<ForgeProbeCheck> {
        if account.scope.is_empty() {
            return None;
        }
        let said = self.connect_alone(account, token).await;
        let check = probed(account, said.map_err(|why| self.redactor.redact(why.reason())));
        Some(ForgeProbeCheck {
            message: check.message,
            ok: check.ok,
        })
    }

    async fn connect_alone(&self, account: &Account, token: Secret<String>) -> Result<(), Refusal> {
        // The loader has the rules for scopes and addresses, so it reads the account as if it were in the config file.
        let alone = edit(
            &format!("docker: {{image: {LINUX_IMAGE}}}\n{ALONE}"),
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
                    let settings = Settings::new(&config, &workshop.outside.resources());
                    settings.map(|settings| (config, settings)).map_err(Refusal::from)
                })
        };
        let (config, settings) = self.away(read).await.flatten()?;
        let connector = self.connector(config).await?;
        for account in settings.accounts() {
            connector.connect(account, &settings, Some(token.clone())).await?;
        }
        Ok(())
    }
}

/// `account` as an entry of the config.
fn values(account: &Account) -> Vec<(String, Option<Setting>)> {
    let text = |key: &str, text: &str| (key.to_owned(), Some(Setting::Text(text.to_owned())));
    let instance = account.instance.iter().map(|instance| text("instance", instance));
    [text("forge", account.forge.as_str()), text("scope", &account.scope)]
        .into_iter()
        .chain(instance)
        .chain([(
            "allow_insecure_http".to_owned(),
            Some(Setting::Flag(account.allow_insecure_http)),
        )])
        .collect()
}
