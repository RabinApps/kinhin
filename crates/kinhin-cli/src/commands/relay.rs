//! `relay`: what a Kinhin Relay knows about this machine. `RelayCommand.swift`.
//!
//! The commands ask the server themselves, so they need no daemon. Of Swift's, `relay cache` is missing: this version
//! keeps no caches for the jobs of Relay.

mod jobs;
pub(super) mod sign_in;

use kinhin_config::{Account, Config};
use kinhin_daemon::kinhin_relay::{
    JobsQuery, MachineSettings, MachineWorkspaces, RelayMachine, SettingsChange, Sharing,
};
use kinhin_daemon::{TokenOwner, Workshop};
use kinhin_domain::ForgeId;

use super::auth::{config, failed};
use crate::arguments::{Relay, RelayCommand, RelayJobs, WorkspaceChange};
use crate::failure::{AUTH, CONFIG, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, asked: Relay, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let config = config(&workshop, output).await;
    let account = chosen(config.as_ref(), asked.account.as_deref())?;
    let relay = connect(&workshop, account).await?;
    match asked.command {
        RelayCommand::Workspaces { json, change } => workspaces(&relay, change, json, output).await,
        RelayCommand::Share { choice } => share(&relay, choice.as_deref(), output).await,
        RelayCommand::Settings { key, value, json } => settings(&relay, key.zip(value), json, output).await,
        RelayCommand::Jobs(asked) => jobs(&relay, asked, output).await,
        RelayCommand::Feedback { message, category } => {
            feedback(&relay, message.join(" ").trim(), &category, output).await
        }
    }?;
    Ok(0)
}

/// The account called `name`, or else the only one.
fn chosen<'a>(config: Option<&'a Config>, name: Option<&str>) -> Result<&'a Account, Failure> {
    let accounts = config.into_iter().flat_map(|config| &config.accounts);
    let mut relays = accounts.filter(|account| account.forge == ForgeId::KinhinRelay);
    if let Some(name) = name {
        let named = relays.find(|account| account.name.as_str() == name);
        let text = || format!("no Kinhin Relay account named '{name}' in the config");
        return named.ok_or_else(|| Failure::new(text(), CONFIG));
    }
    match (relays.next(), relays.next()) {
        (Some(only), None) => Ok(only),
        (Some(_), Some(_)) => Err(Failure::new(
            "several Kinhin Relay accounts: pick one with --account NAME",
            USAGE,
        )),
        (None, _) => Err(Failure::new(
            "no Kinhin Relay account in the config: sign this machine in with kinhin auth relay",
            CONFIG,
        )),
    }
}

async fn connect(workshop: &Workshop, account: &Account) -> Result<RelayMachine, Failure> {
    if workshop.has_token(&TokenOwner::of(account)).await == Ok(false) {
        let name = &account.name;
        let text = format!("account '{name}' has no machine token: kinhin auth relay --account {name}");
        return Err(Failure::new(text, AUTH));
    }
    workshop.relay_machine(account).await.map_err(failed)
}

/// `a`, `a and b` or `a, b and c`.
fn listed<'a>(names: impl Iterator<Item = &'a str>) -> String {
    let names: Vec<_> = names.collect();
    match names.split_last() {
        Some((last, others)) if !others.is_empty() => format!("{} and {last}", others.join(", ")),
        _ => names.concat(),
    }
}

async fn workspaces(
    relay: &RelayMachine,
    change: Option<WorkspaceChange>,
    is_json: bool,
    output: &mut Output,
) -> Result<(), Failure> {
    let mut state = relay.workspaces().await?;
    if let Some(change) = change {
        let (action, name, is_used, pool) = match &change {
            WorkspaceChange::Add { name } => ("add", name, true, &state.others),
            WorkspaceChange::Remove { name } => ("remove", name, false, &state.workspaces),
        };
        let wanted = name.to_lowercase();
        let is_it = |text: &str| text.to_lowercase() == wanted;
        // An id is no name that somebody chose, so it comes first.
        let by_id = pool.iter().find(|workspace| workspace.id == *name);
        let found = by_id.or_else(|| {
            pool.iter()
                .find(|workspace| is_it(&workspace.name) || workspace.slug.as_deref().is_some_and(is_it))
        });
        let unknown = || Failure::new(format!("no workspace '{name}' to {action}"), USAGE);
        let id = found.ok_or_else(unknown)?.id.clone();
        state = relay.set_workspace(&id, is_used).await?;
    }
    if is_json {
        output.print_json(&state);
    } else {
        show_workspaces(&state, output);
    }
    Ok(())
}

fn show_workspaces(state: &MachineWorkspaces, output: &mut Output) {
    let names = listed(state.workspaces.iter().map(|workspace| workspace.name.as_str()));
    let names = if names.is_empty() { "no workspace" } else { &names };
    output.print(&format!("{} takes jobs from {names}.", state.machine.name));
    if !state.others.is_empty() {
        let others = listed(state.others.iter().map(|workspace| workspace.name.as_str()));
        output.print(&format!("It could also take jobs from: {others}"));
    }
}

async fn share(relay: &RelayMachine, choice: Option<&str>, output: &mut Output) -> Result<(), Failure> {
    let Some(choice) = choice else {
        let machine = relay.workspaces().await?.machine;
        let sharing = Sharing::from_choice(&machine.sharing).map_or(&*machine.sharing, |sharing| sharing.choice());
        output.print(&format!("{} is shared with: {sharing}", machine.name));
        return Ok(());
    };
    let wrong = || {
        let text = "use kinhin relay share only-me or kinhin relay share anyone";
        Failure::new(text, USAGE)
    };
    let sharing = Sharing::from_choice(choice).ok_or_else(wrong)?;
    output.print(match relay.set_sharing(sharing).await? {
        Sharing::OnlyMe => "Now runs only jobs you started.",
        Sharing::Anyone => "Now runs any job in its workspaces.",
    });
    Ok(())
}

async fn settings(
    relay: &RelayMachine,
    change: Option<(String, String)>,
    is_json: bool,
    output: &mut Output,
) -> Result<(), Failure> {
    let settings = match change {
        None => relay.settings().await?,
        Some((key, value)) => {
            let wrong = || {
                let keys = SettingsChange::KEYS.join(", ");
                Failure::new(format!("'{value}' isn't a value for '{key}' (keys: {keys})"), USAGE)
            };
            let change = SettingsChange::new(&key, &value).ok_or_else(wrong)?;
            relay.change_settings(&change).await?
        }
    };
    if is_json {
        output.print_json(&settings);
    } else {
        show_settings(&settings, output);
    }
    Ok(())
}

fn show_settings(settings: &MachineSettings, output: &mut Output) {
    let workspaces = if settings.workspaces.is_empty() {
        "none".to_owned()
    } else {
        settings.workspaces.join(", ")
    };
    let local_network = if settings.local_network { "on" } else { "off" };
    let values = [
        settings.sharing.choice().to_owned(),
        workspaces,
        settings.cache_gb.to_string(),
        settings.cache_total_gb.to_string(),
        settings.cache_days.to_string(),
        settings.docker_cache_gb.to_string(),
        local_network.to_owned(),
    ];
    for (key, value) in SettingsChange::KEYS.iter().zip(values) {
        output.print(&format!("{key:<16}{value}"));
    }
}

async fn jobs(relay: &RelayMachine, asked: RelayJobs, output: &mut Output) -> Result<(), Failure> {
    if let Some(id) = asked.id {
        let gone = || {
            let text = format!("job {id} didn't run on this machine, or it's older than a week");
            Failure::new(text, NEEDS_ATTENTION)
        };
        output.print_json(&relay.job(id).await?.ok_or_else(gone)?);
        return Ok(());
    }
    let query = JobsQuery {
        limit: asked.limit,
        before: asked.before,
        since: asked.since,
        repo: asked.repo,
        workflow: asked.workflow,
        result: asked.result,
    };
    let page = relay.jobs(&query).await?;
    if asked.json {
        output.print_json(&page);
    } else {
        output.print(&jobs::shown(&page));
    }
    Ok(())
}

async fn feedback(relay: &RelayMachine, message: &str, category: &str, output: &mut Output) -> Result<(), Failure> {
    if message.is_empty() {
        return Err(Failure::new("say what to send: kinhin relay feedback \"…\"", USAGE));
    }
    relay.send_feedback(message, category).await?;
    output.print("Sent. Thanks for telling us.");
    Ok(())
}
