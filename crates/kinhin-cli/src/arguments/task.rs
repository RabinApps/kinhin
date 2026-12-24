//! The command line of `task`. So far only what is about secrets.

use clap::Subcommand;

/// What to do with the tasks.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum TaskCommand {
    /// Store a value for the secrets of a task
    ///
    /// ITEM is what `secrets:` of the task names. Without --token-stdin the value is read from a hidden prompt. It is
    /// never an argument: those end up in the history of the shell.
    SetSecret {
        /// The name the value is stored under
        item: String,
        /// Read the value from standard input, for scripts and files
        #[arg(long)]
        token_stdin: bool,
    },
    /// List, check, replace and remove stored values. None is ever shown
    Secrets {
        #[command(subcommand)]
        command: SecretsCommand,
    },
}

/// What to do with the stored values.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum SecretsCommand {
    /// List the items that the tasks use
    List,
    /// Say whether an item has a value
    ///
    /// Exits 0 when it has, 1 when not.
    Check {
        /// The name of the item
        item: String,
    },
    /// Store another value for an item
    Rotate {
        /// The name of the item
        item: String,
        /// Read the value from standard input
        #[arg(long)]
        token_stdin: bool,
    },
    /// Remove the value of an item
    Delete {
        /// The name of the item
        item: String,
    },
}
