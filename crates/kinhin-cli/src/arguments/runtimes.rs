//! The command line of `runtimes`.

use clap::{Args, Subcommand};

/// Where jobs run.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
#[command(args_conflicts_with_subcommands = true)]
pub(crate) struct Runtimes {
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
    /// Skip the runtime health probes
    #[arg(long)]
    pub(crate) no_health: bool,
    #[command(subcommand)]
    pub(crate) command: Option<RuntimesCommand>,
}

/// What to change about them.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RuntimesCommand {
    /// Edit the repo and workflow routes
    ///
    /// A running daemon reloads route changes live.
    Route {
        #[command(subcommand)]
        command: RouteCommand,
    },
    /// Show or change the CPUs and memory of instances
    ///
    /// Running instances keep their size; a running daemon applies it to new ones.
    Size(Size),
}

/// What to do with a route.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RouteCommand {
    /// Route a repo or workflow to a runtime
    Add {
        /// A repo (owner/repo) or a workflow (owner/repo@Name)
        pattern: Option<String>,
        /// tart, appleContainer, docker, hyperV or host
        runtime: Option<String>,
        /// Required for host (jobs run unisolated on this machine)
        #[arg(long)]
        consent: bool,
    },
    /// Delete a route
    Remove {
        /// The repo or workflow of the route
        pattern: Option<String>,
    },
}

/// Whose size, and how large.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Size {
    /// tart, appleContainer, docker or hyperV (default: show every size)
    pub(crate) runtime: Option<String>,
    /// An Apple container pool
    #[arg(long, value_name = "NAME")]
    pub(crate) pool: Option<String>,
    /// CPUs per instance
    // Text, so that the message about a wrong one is that of Swift.
    #[arg(long, value_name = "N", allow_hyphen_values = true)]
    pub(crate) cpu: Option<String>,
    /// Memory per instance
    #[arg(long, value_name = "GB", allow_hyphen_values = true)]
    pub(crate) memory: Option<String>,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

impl Runtimes {
    pub(crate) fn is_json(&self) -> bool {
        match &self.command {
            None => self.json,
            Some(RuntimesCommand::Size(size)) => size.json,
            Some(RuntimesCommand::Route { .. }) => false,
        }
    }
}
