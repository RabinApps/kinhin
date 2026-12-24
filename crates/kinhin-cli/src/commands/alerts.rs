//! `alerts test` and `alerts set-token`. `AlertsCommand.swift`. Neither needs a daemon.

use kinhin_daemon::TokenOwner;
use kinhin_schema::SecretText;

use super::secret::{Prompt, cancelled};
use crate::arguments::AlertsCommand;
use crate::failure::{AUTH, Failure, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, command: AlertsCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        AlertsCommand::Test { webhook } => test(machine, webhook.as_deref(), output).await,
        AlertsCommand::SetToken { name, token_stdin } => set_token(machine, &name, token_stdin, output).await,
    }
}

/// Exits with 3 when there is no webhook to try, and with 4 when one did not take the message.
async fn test(machine: Machine, webhook: Option<&str>, output: &mut Output) -> Result<u8, Failure> {
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _) = machine.workshop()?;
    let tested = workshop.test_alerts(webhook).await?;
    for line in tested.lines {
        output.print(&line);
    }
    if !tested.is_enabled {
        output.print("note: alerts.enabled is false, so the daemon sends nothing until you turn it on");
    }
    Ok(0)
}

async fn set_token(mut machine: Machine, name: &str, is_piped: bool, output: &mut Output) -> Result<u8, Failure> {
    let owner = TokenOwner::webhook(name).ok_or_else(|| {
        let text = format!(
            "'{name}' cannot be a headers_keychain: use letters, digits, '.', '_' or '-', at most 128 characters"
        );
        Failure::new(text, USAGE)
    })?;
    let mut prompt = Prompt::new(&mut machine)?;
    let question = format!("Paste the token for '{name}' (input hidden), then press Enter:");
    let token = if is_piped {
        prompt.piped().await
    } else {
        prompt.typed(&question, output).await?
    };
    let (workshop, _) = machine.workshop()?;
    let Some(token) = prompt.confirmed(token, &workshop, output).await? else {
        return Ok(cancelled(output));
    };
    let stored = workshop.store_token(&owner, &SecretText::new(token)).await;
    let place = stored.map_err(|refused| Failure::new(refused.reason(), AUTH))?;
    output.print(&format!(
        "alert token '{name}' stored in {place}; point the webhook's headers_keychain at it"
    ));
    Ok(0)
}
