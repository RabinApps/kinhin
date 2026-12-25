//! `keychain-verify`: which stored tokens a daemon can read. `runKeychainVerify` and `AuthEnvironment.readInFreshProcess`.

use std::sync::Arc;

use kinhin_core::command::CommandRunner;
use kinhin_core::credentials::Repaired;
use kinhin_core::paths::Platform;
use kinhin_daemon::{Refusal, TokenRow, tokens_of_new_process};

use crate::failure::{AUTH, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::{Executable, Machine};

/// Prints which tokens can be read without a question to the user.
pub(super) async fn verify(machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let uses_environment = workshop.credentials.uses_environment();
    Ok(show(workshop.verify_tokens().await, uses_environment, output))
}

/// Prints `tokens`. The environment never has any to look at.
fn show(tokens: Result<Vec<Repaired>, Refusal>, uses_environment: bool, output: &mut Output) -> u8 {
    let tokens = match tokens {
        Ok(tokens) => tokens,
        Err(why) => {
            output.note(&format!("keychain enumerate failed: {}", why.reason()));
            return USAGE;
        }
    };
    if tokens.is_empty() {
        output.note(if uses_environment {
            "environment mode: no Keychain to verify"
        } else {
            "no tokens stored: nothing to verify"
        });
        return USAGE;
    }
    let code = if tokens.iter().all(|token| token.is_readable) {
        0
    } else {
        NEEDS_ATTENTION
    };
    let rows: Vec<_> = tokens.into_iter().map(TokenRow::from).collect();
    output.print_json(&rows);
    code
}

/// Looks at the tokens again after the user was asked, in a new process. macOS keeps an answer for the process that asked,
/// so only another one shows whether it was "Always Allow".
pub(super) struct FreshCheck {
    platform: Platform,
    kinhin: Executable,
    runner: Arc<dyn CommandRunner>,
}

impl FreshCheck {
    pub(super) fn new(machine: &Machine) -> Self {
        Self {
            platform: machine.platform,
            kinhin: Arc::clone(&machine.executable),
            runner: Arc::clone(&machine.runner),
        }
    }

    /// `tokens`, of which only those can be read that a new process reads too. The other systems ask nobody, so there
    /// they are what they were.
    pub(super) async fn confirm(&self, tokens: Result<Vec<Repaired>, Refusal>) -> Result<Vec<Repaired>, Failure> {
        let mut tokens = tokens.map_err(|why| Failure::new(why.into_reason(), AUTH))?;
        if self.platform != Platform::MacOs || tokens.is_empty() {
            return Ok(tokens);
        }
        let rows = self.rows().await.map_err(|why| {
            let text = format!("could not verify the access in a new process: {why}");
            Failure::new(text, AUTH)
        })?;
        for token in &mut tokens {
            let is_same = |row: &&Repaired| row.account == token.account && row.is_legacy == token.is_legacy;
            token.is_readable = rows.iter().find(is_same).is_some_and(|row| row.is_readable);
        }
        Ok(tokens)
    }

    async fn rows(&self) -> Result<Vec<Repaired>, String> {
        let kinhin = (self.kinhin)().map_err(|error| error.to_string())?;
        tokens_of_new_process(&kinhin, &*self.runner).await
    }
}

#[cfg(test)]
mod tests;
