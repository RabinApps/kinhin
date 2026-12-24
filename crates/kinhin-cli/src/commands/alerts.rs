//! `alerts test` and `alerts set-token`. `AlertsCommand.swift`. Neither needs a daemon.
//!
//! Swift also offers to encrypt the file with the tokens here, which comes with `auth set`.

use kinhin_daemon::TokenOwner;
use kinhin_schema::SecretText;

use crate::arguments::AlertsCommand;
use crate::failure::{AUTH, CANCELLED, Failure, USAGE};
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
    let Some(token) = secret(&mut machine, name, is_piped, output).await? else {
        output.note("cancelled — nothing was stored");
        return Ok(CANCELLED);
    };
    if token.is_empty() {
        return Err(Failure::new("no token entered", AUTH));
    }
    let (workshop, _) = machine.workshop()?;
    let stored = workshop.store_token(&owner, &SecretText::new(token)).await;
    let place = stored.map_err(|refused| Failure::new(refused.reason(), AUTH))?;
    output.print(&format!(
        "alert token '{name}' stored in {place}; point the webhook's headers_keychain at it"
    ));
    Ok(0)
}

/// What the user types without seeing it, or what a script pipes in. `None` when the user asked to end instead.
/// `readSecretLine`
async fn secret(
    machine: &mut Machine,
    name: &str,
    is_piped: bool,
    output: &mut Output,
) -> Result<Option<String>, Failure> {
    let mut asked = machine.listen_in_terminal()?;
    let hidden = if machine.is_interactive {
        (machine.hide_input)()
    } else {
        None
    };
    if machine.is_interactive && hidden.is_none() && !is_piped {
        let text = "what is typed cannot be hidden here: pipe the token in and add --token-stdin";
        return Err(Failure::new(text, USAGE));
    }
    if !is_piped {
        output.print(&format!(
            "Paste the token for '{name}' (input hidden), then press Enter:"
        ));
    }
    let input = machine.input();
    let typed = tokio::select! {
        biased;
        () = &mut asked => None,
        line = input.line() => Some(line.unwrap_or_default()),
    };
    if hidden.is_some() {
        // The Enter key did not show either.
        output.print("");
    }
    Ok(typed)
}
