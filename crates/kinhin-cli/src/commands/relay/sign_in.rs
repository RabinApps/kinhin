//! `auth relay` and `start --relay`: this machine signs in to a Relay, which gives it an account.

use kinhin_config::{Account, Config, Edit, EntryList, Setting};
use kinhin_core::host;
use kinhin_daemon::kinhin_relay::{RelayError, RelayServer, SignedIn};
use kinhin_daemon::{Client, SetupError, TokenOwner, Workshop};
use kinhin_domain::{AccountName, ForgeId};

use super::listed;
use crate::arguments::SignInToRelay;
use crate::commands::VERSION;
use crate::commands::auth::{failed, reload, store};
use crate::commands::browser::Browser;
use crate::failure::{CONFIG, Failure, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// The name of the first account of a Relay.
const USUAL_NAME: &str = "relay";
/// The most characters of the name that the page suggests for this machine.
const MAX_NAME: usize = 64;

/// What it takes to sign in.
pub(in crate::commands) struct SignIn<'a> {
    pub(in crate::commands) workshop: &'a Workshop,
    pub(in crate::commands) client: &'a Client,
    /// Opens the page. Without one only its address is shown.
    pub(in crate::commands) browser: Option<Browser>,
}

/// `kinhin auth relay`.
pub(in crate::commands) async fn run(
    machine: Machine,
    asked: SignInToRelay,
    output: &mut Output,
) -> Result<u8, Failure> {
    let (client, browser) = (machine.client(), Browser::new(&machine));
    let (workshop, _) = machine.workshop()?;
    let sign_in = SignIn {
        workshop: &workshop,
        client: &client,
        browser: (!asked.no_browser).then_some(browser),
    };
    let wrong = |error| Failure::new(format!("the name of an account: {error}"), USAGE);
    let name = AccountName::new(asked.account).map_err(wrong)?;
    let config = sign_in.config(output).await?;
    let old = config.accounts.iter().find(|account| account.name == name);
    let is_http_allowed = old.is_some_and(|account| account.allow_insecure_http);
    let server = RelayServer::new(asked.server.as_deref(), is_http_allowed, &*workshop.redactor);
    sign_in.run(server, name, old, output).await?;
    output.print("Start the fleet to go online: kinhin start");
    Ok(0)
}

impl SignIn<'_> {
    /// Signs in to the Relay at `address` unless an account of it has a token, so that one command connects this machine
    /// and starts the fleet.
    pub(in crate::commands) async fn ensure(&self, address: &str, output: &mut Output) -> Result<(), Failure> {
        let config = self.config(output).await?;
        let mut relays = config
            .accounts
            .iter()
            .filter(|account| account.forge == ForgeId::KinhinRelay);
        let redactor = &*self.workshop.redactor;
        let old = relays.find(|account| {
            let is_http_allowed = account.allow_insecure_http;
            let its = RelayServer::new(account.instance.as_deref(), is_http_allowed, redactor);
            its.is_ok_and(|its| RelayServer::new(Some(address), is_http_allowed, redactor) == Ok(its))
        });
        let is_http_allowed = old.is_some_and(|account| account.allow_insecure_http);
        let server = RelayServer::new(Some(address), is_http_allowed, redactor)?;
        let name = match old {
            // A token that cannot be read is as good as none: another one takes its place.
            Some(old) if self.workshop.has_token(&TokenOwner::of(old)).await == Ok(true) => return Ok(()),
            Some(old) => old.name.clone(),
            None => free_name(&server, &config.accounts),
        };
        self.run(Ok(server), name, old, output).await
    }

    /// What there is to know from the config file. Without one there is nothing to add an account to, which has to be said
    /// before somebody approves a machine.
    async fn config(&self, output: &mut Output) -> Result<Config, Failure> {
        let (config, problem) = self.workshop.outlined().await;
        let config = config.ok_or_else(|| {
            let missing = || SetupError::NoConfig(self.workshop.paths.config()).to_string();
            Failure::new(problem.clone().unwrap_or_else(missing), CONFIG)
        })?;
        if let Some(problem) = problem {
            output.warn(&format!("the config does not load: {problem}"));
        }
        Ok(config)
    }

    /// Signs in to `server`, or says why there is none, as the account `name`, which is `old` until now if there is one.
    async fn run(
        &self,
        server: Result<RelayServer, RelayError>,
        name: AccountName,
        old: Option<&Account>,
        output: &mut Output,
    ) -> Result<(), Failure> {
        if let Some(clash) = old.filter(|account| account.forge != ForgeId::KinhinRelay) {
            let forge = clash.forge.display_name();
            let text = format!("account '{name}' is a {forge} account; pick another --account");
            return Err(Failure::new(text, USAGE));
        }
        let sign_in = server.map_err(Failure::from);
        let sign_in = sign_in.and_then(|server| self.workshop.relay_sign_in(server).map_err(failed));
        let pending = sign_in?.start(&machine_name(&host::name()), VERSION).await?;
        output.print(&format!(
            "To sign this machine in to Kinhin Relay, approve code {} at:\n  {}",
            pending.user_code(),
            pending.link()
        ));
        if let Some(browser) = &self.browser {
            browser.open_beside(pending.link()).await;
        }
        output.print("Waiting for approval… (Ctrl-C to cancel)");
        let signed_in = pending.finish().await?;
        let account = account(name, &signed_in, old);
        self.save(&account, old.is_some(), &signed_in, output).await?;
        let (name, machine) = (&account.name, &signed_in.machine_name);
        output.print(&format!(
            "Signed in as {machine} (account '{name}', machine {}).",
            account.scope
        ));
        let workspaces = listed(signed_in.workspaces.iter().map(String::as_str));
        if workspaces.is_empty() {
            output.print("It takes jobs from no workspace yet: kinhin relay workspaces add WORKSPACE");
        } else {
            output.print(&format!("It takes jobs from {workspaces}."));
        }
        Ok(())
    }

    /// Unlike Swift, which stores the token first: a daemon that runs would use it for the machine that the old account is.
    async fn save(
        &self,
        account: &Account,
        is_known: bool,
        signed_in: &SignedIn,
        output: &mut Output,
    ) -> Result<(), Failure> {
        let saved = if is_known {
            let server = account.instance.clone().map(Setting::Text);
            self.workshop
                .edit_config(Edit::Update {
                    list: EntryList::Accounts,
                    name: account.name.to_string(),
                    new_name: None,
                    values: vec![
                        ("scope".to_owned(), Some(Setting::Text(account.scope.clone()))),
                        ("instance".to_owned(), server),
                    ],
                })
                .await
        } else {
            self.workshop.add_account(account).await
        };
        saved.map_err(failed)?;
        let token = signed_in.credentials.token().expose().clone();
        store(self.client, self.workshop, &TokenOwner::of(account), token).await?;
        reload(self.client, output).await;
        Ok(())
    }
}

/// The account of a machine that signed in.
fn account(name: AccountName, signed_in: &SignedIn, old: Option<&Account>) -> Account {
    let credentials = &signed_in.credentials;
    let server = credentials.server();
    Account {
        name,
        forge: ForgeId::KinhinRelay,
        scope: credentials.machine_id().to_owned(),
        instance: (!server.is_hosted()).then(|| server.origin().to_owned()),
        labels: None,
        allow_insecure_http: old.is_some_and(|account| account.allow_insecure_http),
        scale_set: None,
        isolation: None,
    }
}

/// What to call this machine, whose name in the network is `host`.
fn machine_name(host: &str) -> String {
    let name = host.strip_suffix(".local").unwrap_or(host);
    name.trim().chars().take(MAX_NAME).collect()
}

/// `relay`, or one with the host of `server` when that is taken, so that a Relay on this machine never takes the place of
/// the hosted one.
fn free_name(server: &RelayServer, accounts: &[Account]) -> AccountName {
    let plain = |letter: char| if letter.is_ascii_alphanumeric() { letter } else { '-' };
    // Short enough to be a name, also with a number behind it.
    let host: String = server.host().chars().map(plain).take(20).collect();
    let numbered = (2_u32..).map(|number| format!("{USUAL_NAME}-{host}-{number}"));
    let names = [USUAL_NAME.to_owned(), format!("{USUAL_NAME}-{host}")];
    let free = names.into_iter().chain(numbered).find_map(|name| {
        let is_taken = accounts.iter().any(|account| account.name.as_str() == name);
        AccountName::new(name).ok().filter(|_| !is_taken)
    });
    free.unwrap_or(ForgeId::KinhinRelay.into())
}

#[cfg(test)]
mod tests {
    use kinhin_core::redact::LogRedactor;

    use super::*;

    #[test]
    fn a_machine_has_a_short_name() {
        assert_eq!(machine_name("mini.local"), "mini");
        assert_eq!(machine_name(" build box "), "build box");
        assert_eq!(machine_name(&"ä".repeat(70)), "ä".repeat(64));
    }

    #[test]
    fn an_account_takes_no_name_that_is_there() {
        let redactor = LogRedactor::new().unwrap();
        let named = |name: &str| Account {
            name: AccountName::new(name).unwrap(),
            forge: ForgeId::GitHub,
            scope: String::new(),
            instance: None,
            labels: None,
            allow_insecure_http: false,
            scale_set: None,
            isolation: None,
        };
        let taken = ["relay", "relay-127-0-0-1", "relay-127-0-0-1-2"].map(named);
        for (count, expected) in ["relay", "relay-127-0-0-1", "relay-127-0-0-1-2", "relay-127-0-0-1-3"]
            .into_iter()
            .enumerate()
        {
            let server = RelayServer::new(Some("http://127.0.0.1:3000"), false, &redactor).unwrap();
            assert_eq!(free_name(&server, &taken[..count]).as_str(), expected);
        }
        let long = RelayServer::new(
            Some("https://a-very-long-name-of-a-relay.example.com"),
            false,
            &redactor,
        );
        assert_eq!(free_name(&long.unwrap(), &taken).as_str(), "relay-a-very-long-name-of-");
    }
}
