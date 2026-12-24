//! `kinhin sandbox`: the sandbox that keeps tasks from this machine. `SandboxCommand` of the catalog.

use clap::{Args, Subcommand};

use super::Format;

/// What to do with the sandbox.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum SandboxCommand {
    /// Show whether tasks can run in the sandbox here, and what it allows
    ///
    /// Works without a daemon. Exits 0 when they can, 1 when something is missing.
    Status(Format),
    /// Make the separate macOS users for `isolation: strict` tasks (not in this version yet)
    #[command(visible_alias = "setup")]
    Install(Rest),
    /// Remove these users again (not in this version yet)
    Uninstall(Rest),
    /// Let sandboxed tasks run as your own macOS user (not in this version yet)
    AllowOwnUser,
    /// Take that back (not in this version yet)
    RefuseOwnUser,
}

/// What a command that is refused was given. Its flags are no error of their own.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Rest {
    #[arg(hide = true, trailing_var_arg = true, allow_hyphen_values = true)]
    rest: Vec<String>,
}

impl SandboxCommand {
    pub(super) const fn is_json(&self) -> bool {
        matches!(self, Self::Status(Format { json: true, .. }))
    }
}
