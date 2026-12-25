//! `kinhin update`.

use clap::Args;

/// What to do about a newer version.
#[derive(Args, Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Update {
    /// Only say whether there is a newer version. Exits 1 when there is
    #[arg(long, conflicts_with_all = ["yes", "restart_daemon"])]
    pub(crate) check: bool,
    #[command(flatten)]
    pub(crate) install: Install,
    /// Machine-readable output on stdout: with --check one document, with --yes one line for each step
    #[arg(long)]
    pub(crate) json: bool,
}

/// How a newer version is installed.
#[derive(Args, Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Install {
    /// Do not ask
    #[arg(long)]
    pub(crate) yes: bool,
    /// Restart the installed daemon afterwards, draining first
    ///
    /// Jobs that run go on. Without this the daemon stays the old version until it is restarted.
    #[arg(long)]
    pub(crate) restart_daemon: bool,
}
