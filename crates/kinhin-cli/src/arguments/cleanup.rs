//! `cleanup`.

use clap::Args;

/// What to remove, and whether to do it.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct CleanupArguments {
    /// Everything below, as without any of them
    #[arg(long)]
    pub(crate) all: bool,
    #[command(flatten)]
    pub(crate) parts: CleanupParts,
    #[command(flatten)]
    pub(crate) mode: CleanupMode,
    /// Machine-readable output on stdout; it only reports
    #[arg(long)]
    pub(crate) json: bool,
}

/// The kinds of things there are.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct CleanupParts {
    /// Instances that nobody looks after any more, and VMs that a killed image build left
    #[arg(long)]
    pub(crate) vms: bool,
    /// The images that kinhin made or downloaded to make one
    #[arg(long)]
    pub(crate) image: bool,
    /// The downloads of toolchains that jobs share
    #[arg(long)]
    pub(crate) cache: bool,
}

/// Whether to do it.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct CleanupMode {
    /// Remove it. Without this nothing changes
    #[arg(long)]
    pub(crate) yes: bool,
    /// Only show what would go, as without --yes
    #[arg(long, conflicts_with = "yes")]
    dry_run: bool,
}
