//! Has the sandbox users of a Mac removed. `SandboxUninstall.swift`.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner, failure_excerpt};
use kinhin_core::redact::LogRedactor;
use tokio_util::sync::CancellationToken;

/// Somebody has to type a password, and processes have to end.
const LONGEST: Duration = Duration::from_mins(5);
/// What to do by hand.
const BY_HAND: &str = r#"run sudo "$(command -v kinhin)" sandbox uninstall"#;

/// Runs `kinhin sandbox uninstall` as root. That command looks itself what there is and what is kinhin's.
///
/// `sudo` gets this program by its path: it has a `PATH` of its own, where another copy can be.
pub struct UsersUninstall {
    /// Where their homes are.
    pub homes: PathBuf,
    /// Runs the command.
    pub commands: Arc<dyn CommandRunner>,
    /// This program, without links. `None` when nobody can tell.
    pub kinhin: Option<PathBuf>,
    /// Who runs it.
    pub effective_user: u32,
    /// Whether somebody can type a password. Without a terminal `sudo` fails instead of waiting for one.
    pub is_interactive: bool,
}

impl UsersUninstall {
    pub(super) async fn run(&self, redactor: &LogRedactor) -> Result<(), String> {
        let failed = |why: &str| format!("the sandbox users could not be removed: {why}; {BY_HAND}");
        let kinhin = self.kinhin.as_ref().and_then(|kinhin| kinhin.to_str());
        let kinhin = kinhin.ok_or_else(|| failed("this program does not know where it is"))?;
        let uninstall = ["sandbox", "uninstall"];
        let command = match (self.effective_user, self.is_interactive) {
            (0, _) => Command::new(kinhin, uninstall),
            (_, true) => Command::new("/usr/bin/sudo", [kinhin].iter().chain(&uninstall).copied()),
            (_, false) => Command::new("/usr/bin/sudo", ["-n", kinhin].iter().chain(&uninstall).copied()),
        };
        let command = Command {
            timeout: LONGEST,
            ..command
        };
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        let result = result.map_err(|error| failed(&error.to_string()))?;
        if result.exit_code == 0 {
            return Ok(());
        }
        Err(failed(&failure_excerpt(&result, redactor)))
    }
}
