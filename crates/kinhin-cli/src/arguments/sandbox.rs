//! `kinhin sandbox`: the sandbox that keeps tasks from this machine. `SandboxCommand` of the catalog.

use clap::Subcommand;

use super::Format;

/// What to do with the sandbox.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum SandboxCommand {
    /// Show whether tasks can run in the sandbox here, and what it allows
    ///
    /// Works without a daemon. Exits 0 when they can, 1 when something is missing.
    Status(Format),
    /// Make the separate macOS users for `isolation: strict` tasks, or repair them
    ///
    /// It needs root: sudo "$(command -v kinhin)" sandbox setup
    #[command(visible_alias = "setup")]
    Install {
        /// How many users Swift's kinhin finds here, from 1 to 8. Each run of this one gets a user of its own
        #[arg(long, value_name = "N")]
        users: Option<u32>,
        /// Only show what it would do. Needs no root
        #[arg(long)]
        dry_run: bool,
    },
    /// Remove these users again, with their files
    Uninstall {
        /// Only show what it would do. Needs no root
        #[arg(long)]
        dry_run: bool,
    },
    /// What `sudo` runs for a task: a rule names each of these command lines
    #[command(hide = true)]
    Ephemeral {
        #[arg(trailing_var_arg = true, allow_hyphen_values = true)]
        words: Vec<String>,
    },
    /// Let sandboxed tasks run as your own macOS user
    ///
    /// They can read the variables of your other programs then. It needs root: sudo "$(command -v kinhin)" sandbox
    /// allow-own-user
    AllowOwnUser,
    /// Take that back. It needs root too
    RefuseOwnUser,
}

impl SandboxCommand {
    pub(super) const fn is_json(&self) -> bool {
        matches!(self, Self::Status(Format { json: true, .. }))
    }
}
