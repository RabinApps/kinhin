//! Reading the stored tokens in a new process. macOS keeps an answer of the user for the process that asked, so only
//! another one shows whether it was "Always Allow". `KeychainVerifyRow`.

use std::path::Path;

use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::credentials::Repaired;
use serde::{Deserialize, Serialize};
use tokio_util::sync::CancellationToken;

/// One stored token in the answer of `kinhin keychain-verify`. The names are a contract: add, never rename.
#[derive(Debug, Deserialize, Serialize)]
pub struct TokenRow {
    account: String,
    legacy: bool,
    ok: bool,
}

impl From<Repaired> for TokenRow {
    fn from(token: Repaired) -> Self {
        Self {
            account: token.account,
            legacy: token.is_legacy,
            ok: token.is_readable,
        }
    }
}

impl From<TokenRow> for Repaired {
    fn from(row: TokenRow) -> Self {
        Self {
            account: row.account,
            is_legacy: row.legacy,
            is_readable: row.ok,
        }
    }
}

/// Every stored token, and whether a new process of the command `kinhin` can read it without a question to the user.
///
/// # Errors
/// Why nobody knows, also when no token is stored.
pub async fn tokens_of_new_process(kinhin: &Path, runner: &dyn CommandRunner) -> Result<Vec<Repaired>, String> {
    let command = Command::new(kinhin, ["keychain-verify"]);
    let result = runner.run(&command, &CancellationToken::new()).await;
    let result = result.map_err(|error| error.to_string())?;
    // It also answers when a token cannot be read, and fails then.
    let rows: Vec<TokenRow> = serde_json::from_str(&result.stdout).map_err(|_| "it gave no answer".to_owned())?;
    Ok(rows.into_iter().map(Repaired::from).collect())
}
