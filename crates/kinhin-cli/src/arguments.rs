//! The command line. `CommandCatalog` for the commands that are ported.

use std::ffi::OsString;

use clap::error::ErrorKind;
use clap::{Args, Parser, Subcommand};

use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// Run and control kinhin's fleet of CI runners.
///
/// This is an early version of kinhin in Rust. It only runs jobs of GitHub, Gitea and Forgejo so far, in Docker
/// containers or, except for GitHub, on this machine itself, and has only the commands below. Use `kinhin` for
/// everything else.
#[derive(Debug, Parser)]
#[command(name = "kinhin-rs", version, disable_help_subcommand = true)]
pub(crate) struct Arguments {
    #[command(subcommand)]
    pub(crate) command: Command,
}

#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum Command {
    /// Run the fleet and answer the app and the other commands, until SIGTERM or Ctrl-C
    ///
    /// The instances stay when it ends, and the next daemon goes on with them.
    #[command(args_conflicts_with_subcommands = true)]
    Daemon {
        #[command(subcommand)]
        service: Option<ServiceCommand>,
    },
    /// Show the fleet's status
    ///
    /// Exits 0 when a daemon is running, 1 when it is not.
    Status(Format),
    /// Start the daemon's fleet, or run the fleet here until Ctrl-C when no daemon is running
    Start,
    /// Stop the daemon's fleet and remove its instances
    Stop(Format),
    /// Start no new instances until `resume`
    Pause(Format),
    /// Go on after `pause`
    Resume(Format),
    /// Show the last log lines
    Logs {
        /// How many lines
        #[arg(short = 'n', value_name = "N", default_value = "50", allow_hyphen_values = true)]
        count: String,
    },
    /// Check this machine, the config and the tokens
    ///
    /// Works without a daemon. Exits 0 when a fleet can run, 1 when something needs attention.
    Doctor {
        #[command(flatten)]
        format: Format,
        /// Also ask each forge whether it takes its token
        #[arg(long)]
        check_tokens: bool,
    },
    /// Show what healing did and what waits for you, or decide about it
    ///
    /// Exits 0 when nothing waits for you, 1 when something does or no daemon is running.
    #[command(args_conflicts_with_subcommands = true)]
    Heal {
        #[command(flatten)]
        format: Format,
        #[command(subcommand)]
        decision: Option<Decision>,
    },
    /// Remove what kinhin keeps on this machine, for ever
    ///
    /// It shows what goes and asks twice. Exits 1 when something was left behind.
    Reset {
        /// How much: config, daemon or all
        #[arg(long)]
        scope: Option<String>,
        /// Do not ask
        #[arg(long)]
        yes: bool,
    },
    /// Install what is missing
    Setup {
        #[command(subcommand)]
        command: SetupCommand,
    },
}

/// What to do with an event of healing.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum Decision {
    /// Let a repair run that waits for it
    Approve {
        /// The id of the event
        id: String,
    },
    /// Take an event off the list
    Dismiss {
        /// The id of the event
        id: String,
    },
}

/// What to set up. So far only the repairs.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum SetupCommand {
    /// Install a missing prerequisite
    Repair {
        #[command(subcommand)]
        target: RepairTarget,
    },
}

/// What can be installed.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RepairTarget {
    /// Install the runner agent for host runs
    ///
    /// Host runs are unisolated, on this machine. The agent is Gitea's runner, which also serves Forgejo. It comes from
    /// gitea.com and has to have the SHA-256 that its release publishes. One that is installed already is kept.
    HostAgent,
}

/// What to do with the daemon as a service, which runs at login. `DaemonCommand` of the catalog.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ServiceCommand {
    /// Install and start the daemon as a service of yours: with launchd on macOS, with systemd on Linux
    Install,
    /// Restart the installed daemon, draining first
    ///
    /// Jobs that run go on. New instances and tasks wait for the new daemon, and a pause or a stop survives.
    Restart {
        /// Do not wait for instances that are still starting, and cancel the tasks that run
        #[arg(long)]
        force: bool,
    },
    /// Stop the installed daemon and remove the service
    Uninstall,
}

/// How a command answers.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct Format {
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
    /// Print nothing; the exit code is the answer
    #[arg(long, short)]
    pub(crate) quiet: bool,
}

impl Command {
    pub(crate) const fn is_json(&self) -> bool {
        match self {
            Self::Status(format)
            | Self::Stop(format)
            | Self::Pause(format)
            | Self::Resume(format)
            | Self::Doctor { format, .. }
            | Self::Heal { format, .. } => format.json,
            Self::Daemon { .. } | Self::Start | Self::Logs { .. } | Self::Reset { .. } | Self::Setup { .. } => false,
        }
    }
}

/// Why no command runs.
pub(crate) enum Stop {
    /// The user asked for the help or the version.
    Answer(String),
    /// The command line is wrong.
    Usage {
        why: String,
        /// `--json` is on it.
        is_json: bool,
    },
}

impl Stop {
    /// Prints it and returns the exit code.
    pub(crate) fn show(self, output: &mut Output) -> u8 {
        match self {
            Self::Answer(text) => {
                output.print(&text);
                0
            }
            Self::Usage { why, is_json } => {
                output.use_json(is_json);
                output.fail(&Failure::new(why, USAGE))
            }
        }
    }
}

/// Reads the command line, whose first word is the name of the program.
pub(crate) fn parse(arguments: &[OsString]) -> Result<Arguments, Stop> {
    Arguments::try_parse_from(arguments).map_err(|error| {
        let text = error.render().to_string();
        let text = text.trim_end();
        if matches!(error.kind(), ErrorKind::DisplayHelp | ErrorKind::DisplayVersion) {
            Stop::Answer(text.to_owned())
        } else {
            Stop::Usage {
                why: text.strip_prefix("error: ").unwrap_or(text).to_owned(),
                is_json: arguments.iter().any(|argument| argument == "--json"),
            }
        }
    })
}
