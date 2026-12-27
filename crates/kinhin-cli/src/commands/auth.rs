//! `auth`: the accounts and their tokens. `AuthCommand.swift` and `AuthTarget.swift`.
//!
//! A daemon that runs gets a new token to store: it is the one that uses it, it says at once whether the forge takes it,
//! and only one process writes the file with the tokens. Without one, or with one that is too old for that, this process
//! stores it. No command shows a token, nor how one starts, which Swift does.

use kinhin_config::{Account, Config};
use kinhin_core::credentials::Repaired;
use kinhin_daemon::{AccountToken, Client, Error, Refusal, TokenOwner, Workshop};
use kinhin_domain::{AccountName, ForgeId};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{CredentialState, DoctorReplyAuth};
use serde::Serialize;

use super::keychain::FreshCheck;
use super::relay::sign_in;
use super::secret::{Prompt, cancelled};
use crate::arguments::{AddAccount, AuthCommand, SetToken, TokenStatus, TokenTarget};
use crate::failure::{AUTH, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;
use crate::requirements::requirements;

/// The forges whose token can be stored before there is an account. `AccountConfig.reservedNames`
const PRIMARY: [ForgeId; 3] = [ForgeId::GitHub, ForgeId::Gitea, ForgeId::Forgejo];

pub(super) async fn run(machine: Machine, command: AuthCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        AuthCommand::Set(asked) if asked.hyperv => set_guest_password(machine, asked.token_stdin, output).await,
        AuthCommand::Set(asked) => set(machine, asked, output).await,
        AuthCommand::Add(asked) => add(machine, asked, output).await,
        AuthCommand::List { json } => list(machine, json, output).await,
        AuthCommand::Remove { name } => remove(machine, &name, output).await,
        AuthCommand::Repair => repair(machine, output).await,
        AuthCommand::Status(asked) => status(machine, asked, output).await,
        AuthCommand::Relay(asked) => sign_in::run(machine, asked, output).await,
        AuthCommand::Clear(target) => clear(machine, &target, output).await,
    }
}

/// Whose token a command is about.
#[derive(Debug, PartialEq, Eq)]
struct Target {
    forge: ForgeId,
    name: AccountName,
    /// The account in the config, if it is there already.
    account: Option<Account>,
}

impl Target {
    fn of(account: &Account) -> Self {
        Self {
            forge: account.forge,
            name: account.name.clone(),
            account: Some(account.clone()),
        }
    }

    fn owner(&self) -> TokenOwner {
        TokenOwner::Account {
            forge: self.forge,
            name: self.name.clone(),
        }
    }

    /// Whether it is the account that is named like its forge.
    fn is_primary(&self) -> bool {
        self.name == AccountName::from(self.forge)
    }

    /// What messages call the token.
    fn label(&self) -> String {
        let kind = match self.forge {
            ForgeId::GitHub => "GitHub PAT",
            ForgeId::Gitea => "Gitea access token",
            ForgeId::Forgejo => "Forgejo access token",
            ForgeId::GitLab => "GitLab access token",
            ForgeId::Buildkite => "Buildkite API access token",
            ForgeId::AzureDevOps => "Azure DevOps personal access token",
            ForgeId::Bitbucket => "Bitbucket access token",
            ForgeId::KinhinRelay => "Kinhin Relay machine token",
        };
        if self.is_primary() {
            kind.to_owned()
        } else {
            format!("{kind} for account '{}'", self.name)
        }
    }

    fn requirements(&self) -> String {
        let account = self.account.as_ref();
        let scope = account.map_or("", |account| &account.scope);
        requirements(
            self.forge,
            scope,
            account.and_then(|account| account.instance.as_deref()),
        )
    }
}

/// The account `asked` means. A forge means the account that is named like it, or else its first one. Swift takes the
/// name of the forge even when no account has it, and then nobody reads the token.
fn resolve(asked: &TokenTarget, config: Option<&Config>) -> Result<Target, Failure> {
    let accounts = config.map_or(&[][..], |config| &config.accounts);
    let named = |name: &str| accounts.iter().find(|account| account.name.as_str() == name);
    let flag = asked.forge.forge();
    let waiting = |forge: ForgeId| Target {
        forge,
        name: forge.into(),
        account: None,
    };
    let Some(name) = &asked.account else {
        let forge = flag.unwrap_or(ForgeId::GitHub);
        let of_forge = || accounts.iter().filter(|account| account.forge == forge);
        let primary = of_forge().find(|account| account.name.as_str() == forge.as_str());
        let found = primary.or_else(|| of_forge().next()).map(Target::of);
        let found = found.or_else(|| PRIMARY.contains(&forge).then(|| waiting(forge)));
        return found.ok_or_else(|| {
            let way_out = if forge == ForgeId::KinhinRelay {
                "sign this machine in first: kinhin auth relay".to_owned()
            } else {
                format!("add one first: kinhin auth add NAME --{} --scope SCOPE", forge.as_str())
            };
            let text = format!("no {} account in config — {way_out}", forge.display_name());
            Failure::new(text, AUTH)
        });
    };
    let early = || ForgeId::from_raw(name).filter(|forge| PRIMARY.contains(forge));
    let found = named(name).map(Target::of).or_else(|| early().map(waiting));
    let target = found.ok_or_else(|| {
        let text = format!(
            "no account '{name}' in config — add it first: kinhin auth add {name} {} --scope SCOPE",
            forge_flags("|")
        );
        Failure::new(text, AUTH)
    })?;
    match flag {
        Some(forge) if forge != target.forge => {
            let (its, asked) = (target.forge.display_name(), forge.as_str());
            Err(Failure::new(
                format!("the account '{name}' is one of {its}, so --{asked} does not fit"),
                USAGE,
            ))
        }
        Some(_) | None => Ok(target),
    }
}

/// `--github|--gitea|…`
fn forge_flags(between: &str) -> String {
    let flags: Vec<_> = ForgeId::ALL
        .iter()
        .map(|forge| format!("--{}", forge.as_str()))
        .collect();
    flags.join(between)
}

/// What there is to know from the config. One that does not load is no reason to stop: a token does not depend on it.
pub(super) async fn config(workshop: &Workshop, output: &mut Output) -> Option<Config> {
    let (config, problem) = workshop.outlined().await;
    if let Some(problem) = problem {
        output.warn(&format!("the config does not load: {problem}"));
    }
    config
}

pub(super) fn failed(why: Refusal) -> Failure {
    Failure::new(why.into_reason(), AUTH)
}

/// A refusal of the daemon in its own words.
fn refused(error: Error) -> Failure {
    match error {
        Error::Rejected(why) => Failure::new(why, AUTH),
        error => error.into(),
    }
}

/// The token a script pipes in.
async fn piped(prompt: &mut Prompt) -> Result<Option<String>, Failure> {
    let token = prompt.piped().await;
    if token.as_ref().is_some_and(String::is_empty) {
        let text = "no token on stdin; pipe it in: printf %s \"$TOKEN\" | kinhin auth set --token-stdin";
        return Err(Failure::new(text, AUTH));
    }
    Ok(token)
}

async fn set(mut machine: Machine, asked: SetToken, output: &mut Output) -> Result<u8, Failure> {
    let (mut prompt, client) = (Prompt::new(&mut machine)?, machine.client());
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _) = machine.workshop()?;
    let config = config(&workshop, output).await;
    let target = resolve(&asked.target, config.as_ref())?;
    let label = target.label();
    let token = if asked.token_stdin {
        piped(&mut prompt).await?
    } else {
        // What the token needs comes first, so that it is made with the right permissions.
        let needed = target.requirements();
        let question = format!("{needed}\n\nPaste your {label} (input hidden), then press Enter:");
        prompt.typed(&question, output).await?
    };
    let Some(token) = prompt.confirmed(token, &workshop, output).await? else {
        return Ok(cancelled(output));
    };
    let stored = store(&client, &workshop, &target.owner(), token).await?;
    output.print(&format!("{label} stored in {}", stored.place));
    if let Some(problem) = stored.problem {
        output.warn(&format!("the daemon does not use it yet: {problem}"));
    }
    Ok(0)
}

/// Stores the password of the Windows in the Hyper-V VMs. A fleet that runs reads it for each script, and one that waits
/// for it starts.
async fn set_guest_password(mut machine: Machine, is_piped: bool, output: &mut Output) -> Result<u8, Failure> {
    let (mut prompt, client) = (Prompt::new(&mut machine)?, machine.client());
    let (workshop, _) = machine.workshop()?;
    let password = if is_piped {
        piped(&mut prompt).await?
    } else {
        let question = "Type the password of hyperv.user in the base disk (input hidden), then press Enter:";
        prompt.typed(question, output).await?
    };
    let Some(password) = prompt.confirmed(password, &workshop, output).await? else {
        return Ok(cancelled(output));
    };
    let stored = workshop.store_guest_password(&SecretText::new(password)).await;
    let place = stored.map_err(failed)?;
    output.print(&format!("password of the Windows in the Hyper-V VMs stored in {place}"));
    reload(&client, output).await;
    Ok(0)
}

/// A token that was saved.
pub(super) struct Stored {
    /// Where, as messages call the place.
    place: &'static str,
    /// Why the daemon that runs does not use it.
    problem: Option<String>,
}

/// Lets the daemon store `token` if one runs that can, and else stores it here. One that is too old hears of it.
pub(super) async fn store(
    client: &Client,
    workshop: &Workshop,
    owner: &TokenOwner,
    token: String,
) -> Result<Stored, Failure> {
    let token = SecretText::new(token);
    let is_alive = client.is_alive().await;
    if is_alive && let Some(reply) = client.credential_set(owner, token.clone()).await.map_err(refused)? {
        return Ok(Stored {
            place: workshop.credentials.place(),
            problem: reply.problem,
        });
    }
    let stored = workshop.store_token(owner, &token).await;
    let place = stored.map_err(failed)?;
    let told = match owner {
        TokenOwner::Account { name, .. } if is_alive => client.replace_account_token(name.as_str(), token).await,
        TokenOwner::Account { .. } | TokenOwner::Webhook(_) => Ok(()),
    };
    let problem = told.err().map(|error| refused(error).message);
    Ok(Stored { place, problem })
}

/// Lets the daemon remove a token if one runs that can, and else removes it here.
async fn forget(client: &Client, workshop: &Workshop, owner: &TokenOwner) -> Result<(), Failure> {
    if client.is_alive().await && client.credential_delete(owner).await.map_err(refused)? {
        return Ok(());
    }
    workshop.remove_token(owner).await.map_err(failed)
}

/// Tells the daemon that runs about the new config file.
pub(super) async fn reload(client: &Client, output: &mut Output) {
    if !client.is_alive().await {
        return;
    }
    if let Err(error) = client.reload_config().await {
        let why = refused(error).message;
        output.warn(&format!("the daemon does not use the new config yet: {why}"));
    }
}

async fn add(mut machine: Machine, asked: AddAccount, output: &mut Output) -> Result<u8, Failure> {
    let (account, is_piped) = new_account(asked)?;
    let (mut prompt, client) = (Prompt::new(&mut machine)?, machine.client());
    // Before the config changes, so that nothing does when there is no token.
    let token = if is_piped {
        let Some(token) = piped(&mut prompt).await? else {
            return Ok(cancelled(output));
        };
        Some(token)
    } else {
        None
    };
    let (workshop, _) = machine.workshop()?;
    workshop.add_account(&account).await.map_err(failed)?;
    let Account { name, forge, scope, .. } = &account;
    output.print(&format!(
        "account '{name}' added to config ({}: {scope})",
        forge.as_str()
    ));
    if let Some(token) = token {
        // What the daemon says to the token alone is no news: it does not know the account yet.
        let stored = store(&client, &workshop, &TokenOwner::of(&account), token).await?;
        output.print(&format!("token stored in {}", stored.place));
    } else {
        output.print(&format!("next: kinhin auth set --account {name}"));
    }
    reload(&client, output).await;
    Ok(0)
}

/// The account a command line describes, and whether its token is piped in.
fn new_account(asked: AddAccount) -> Result<(Account, bool), Failure> {
    let wrong = |text: String| Failure::new(text, USAGE);
    let name = AccountName::new(asked.name).map_err(|error| wrong(format!("the name of an account: {error}")))?;
    let Some(forge) = asked.forge.forge() else {
        return Err(wrong(format!("choose exactly one of {}", forge_flags(", "))));
    };
    let Some(scope) = asked.scope else {
        return Err(wrong(format!("--scope is required ({})", scope_hint(forge))));
    };
    let account = Account {
        name,
        forge,
        scope,
        instance: asked.instance,
        labels: None,
        allow_insecure_http: false,
        scale_set: None,
        isolation: None,
    };
    Ok((account, asked.token_stdin))
}

const fn scope_hint(forge: ForgeId) -> &'static str {
    match forge {
        ForgeId::GitLab => "a GitLab project or group path, e.g. group/project",
        ForgeId::Buildkite => "org-slug/cluster, the cluster's name or id",
        ForgeId::AzureDevOps => "the agent pool's name, with --instance https://dev.azure.com/ORG",
        ForgeId::Bitbucket => "a workspace slug, or workspace/repo-slug for one repository",
        ForgeId::KinhinRelay => "the machine id; easier: kinhin auth relay signs in and adds the account",
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo => "an org name, or owner/name for one repository",
    }
}

async fn remove(machine: Machine, name: &str, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    let (workshop, _) = machine.workshop()?;
    let config = config(&workshop, output).await;
    let mut accounts = config.iter().flat_map(|config| &config.accounts);
    let Some(account) = accounts.find(|account| account.name.as_str() == name) else {
        return Err(Failure::new(format!("no account '{name}' in the accounts: list"), AUTH));
    };
    workshop.remove_account(name).await.map_err(failed)?;
    let forgotten = forget(&client, &workshop, &TokenOwner::of(account)).await;
    let forgotten = forgotten.map_err(|Failure { message, code }| {
        let text = format!("account '{name}' is no longer in the config, but its token may still be stored: {message}");
        Failure::new(text, code)
    });
    if forgotten.is_ok() {
        output.print(&format!("account '{name}' removed (config entry and stored token)"));
    }
    reload(&client, output).await;
    forgotten.and(Ok(0))
}

async fn clear(machine: Machine, asked: &TokenTarget, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    let (workshop, _) = machine.workshop()?;
    let config = config(&workshop, output).await;
    let target = resolve(asked, config.as_ref())?;
    forget(&client, &workshop, &target.owner()).await?;
    output.print(&format!("{} removed", target.label()));
    Ok(0)
}

/// One row of `auth list --json`. The names are a contract: add, never rename.
#[derive(Serialize)]
struct ListedAccount<'a> {
    name: &'a str,
    forge: &'a str,
    scope: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    instance: Option<&'a str>,
    /// `stored`, `none` or `error`.
    token: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<&'a str>,
}

impl<'a> ListedAccount<'a> {
    fn new(row: &'a AccountToken) -> Self {
        let Account {
            name,
            forge,
            scope,
            instance,
            ..
        } = &row.account;
        Self {
            name: name.as_str(),
            forge: forge.as_str(),
            scope,
            instance: instance.as_deref(),
            token: match row.state {
                CredentialState::Present => "stored",
                CredentialState::Missing => "none",
                CredentialState::Locked | CredentialState::Unknown(_) => "error",
            },
            error: row.problem.as_deref(),
        }
    }

    fn line(&self) -> String {
        let place = self.instance.map_or_else(
            || self.scope.to_owned(),
            |instance| format!("{} @ {instance}", self.scope),
        );
        let state = match (self.token, self.error) {
            (_, Some(why)) => format!("token error: {why}"),
            ("stored", None) => "token stored".to_owned(),
            (_, None) => "no token".to_owned(),
        };
        format!("{}\t{}\t{place}\t{state}", self.name, self.forge)
    }
}

async fn list(machine: Machine, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let accounts = config(&workshop, output).await.map(|config| config.accounts);
    let rows = workshop.account_tokens(accounts.unwrap_or_default()).await;
    let show = |rows: Vec<AccountToken>| show_accounts(&rows, is_json, output);
    rows.map(show).map(|()| 0).map_err(failed)
}

fn show_accounts(rows: &[AccountToken], is_json: bool, output: &mut Output) {
    let rows: Vec<_> = rows.iter().map(ListedAccount::new).collect();
    if is_json {
        output.print_json(&rows);
    } else if rows.is_empty() {
        output.print("no accounts configured");
    }
    for row in rows.iter().filter(|_| !is_json) {
        output.print(&row.line());
    }
}

async fn repair(machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let check = FreshCheck::new(&machine);
    let (workshop, _) = machine.workshop()?;
    let tokens = check.confirm(workshop.repair_tokens().await).await;
    let show = |tokens: Vec<Repaired>| {
        let (lines, code) = repaired(&tokens);
        for line in lines {
            output.print(&line);
        }
        code
    };
    tokens.map(show)
}

/// macOS refuses to replace the entry of another build too, so storing it again is not enough there.
#[cfg(target_os = "macos")]
const STILL_BLOCKED: &str = "still blocked: run this again and answer with Always Allow, or delete the entry in the app \
                             Keychain Access and store it again with `kinhin auth set`";
#[cfg(not(target_os = "macos"))]
const STILL_BLOCKED: &str = "still blocked: store it again with `kinhin auth set`";

/// What to say about the tokens that were read, and the exit code.
fn repaired(tokens: &[Repaired]) -> (Vec<String>, u8) {
    if tokens.is_empty() {
        let text = "no tokens stored; store a token first: kinhin auth set".to_owned();
        return (vec![text], NEEDS_ATTENTION);
    }
    let line = |token: &Repaired| {
        let state = if token.is_readable {
            "can be read"
        } else {
            STILL_BLOCKED
        };
        format!("{}: {state}", token.label())
    };
    let is_done = tokens.iter().all(|token| token.is_readable);
    let code = if is_done { 0 } else { NEEDS_ATTENTION };
    (tokens.iter().map(line).collect(), code)
}

/// Asks the forge about a token, or with `--json` only says what is stored.
async fn status(machine: Machine, asked: TokenStatus, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let config = config(&workshop, output).await;
    let TokenStatus { target: asked, format } = asked;
    if format.json {
        let is_one = asked != TokenTarget::default();
        let only = is_one.then(|| resolve(&asked, config.as_ref())).transpose()?;
        let report = workshop.token_report(config).await;
        let show = |report: DoctorReplyAuth| {
            let report = match only {
                Some(target) => narrowed(report, target.name.as_str()),
                None => report,
            };
            if !format.quiet {
                output.print_json(&report);
            }
            if report.all_good { 0 } else { NEEDS_ATTENTION }
        };
        return report.map(show).map_err(failed);
    }
    let target = resolve(&asked, config.as_ref())?;
    let mut say = |text: &str| {
        if !format.quiet {
            output.print(text);
        }
    };
    let stored = workshop.has_token(&target.owner()).await;
    if stored == Ok(false) {
        say(&format!("no {} stored", target.label()));
    }
    if stored != Ok(true) {
        return stored.map_err(failed).and(Ok(NEEDS_ATTENTION));
    }
    let Some(account) = &target.account else {
        let (id, forge) = (target.forge.as_str(), target.forge.display_name());
        let text = format!("no {id} account in config — add one before checking the {forge} token");
        return Err(Failure::new(text, AUTH));
    };
    let server = account.instance.iter().map(|instance| format!(" @ {instance}"));
    let place = format!("{}{}", account.scope, server.collect::<String>());
    say(&format!("token stored, checking {place}…"));
    if let Err(why) = workshop.check_token(account).await {
        say(&format!("token check failed: {}", why.reason()));
        say("");
        say(&target.requirements());
        return Ok(NEEDS_ATTENTION);
    }
    say(&format!("token works against {place}"));
    Ok(0)
}

/// Only what `report` says about the account `name`, and about the forge that is named like it.
fn narrowed(mut report: DoctorReplyAuth, name: &str) -> DoctorReplyAuth {
    report.forges.retain(|forge| forge.id == name);
    report.accounts.retain(|account| account.name == name);
    report.all_good = !report.accounts.is_empty() && report.accounts.iter().all(|account| account.stored);
    report
}

#[cfg(test)]
mod tests;
