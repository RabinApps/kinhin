//! The command lines about what the fleet runs and what waits for it.

use clap::{Args, Subcommand};

/// Which jobs to show, and how.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Shown {
    /// Only jobs from this forge account
    #[arg(long, value_name = "NAME")]
    pub(crate) forge: Option<String>,
    /// Refresh every 2s
    #[arg(long)]
    pub(crate) watch: bool,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// What `jobs` shows.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Jobs {
    /// Only the running jobs
    // The last one counts, as in Swift.
    #[arg(long, overrides_with = "queued")]
    pub(crate) running: bool,
    /// Only the queued jobs
    #[arg(long, overrides_with = "running")]
    pub(crate) queued: bool,
    #[command(flatten)]
    pub(crate) shown: Shown,
}

/// Which queued job is next.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum QueueCommand {
    /// Start the next VM for this job's runtime
    Next {
        /// The id that `kinhin queue` prints, or the start of it when no other has that
        id: String,
        /// Its place among the pinned jobs (1 = first); also moves a pinned job
        #[arg(long, value_name = "N", value_parser = clap::value_parser!(i64).range(1..))]
        at: Option<i64>,
    },
    /// Clear a run-next pin
    Clear {
        /// The id that `kinhin queue` prints, or the start of it when no other has that
        id: String,
    },
}

/// What of a pipeline to show.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Pipeline {
    /// Only this VM (default: every busy one)
    #[arg(value_name = "VM")]
    pub(crate) vm: Option<String>,
    /// Just that job
    #[arg(long, value_name = "NAME|ID", allow_hyphen_values = true)]
    pub(crate) job: Option<String>,
    #[command(flatten)]
    pub(crate) output: StepOutput,
    /// Refresh the pipeline view
    #[arg(long)]
    pub(crate) watch: bool,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// The output that `pipeline` prints instead of the jobs and their steps.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct StepOutput {
    /// Print one step's output
    #[arg(long, value_name = "N|NAME", allow_hyphen_values = true)]
    pub(crate) step: Option<String>,
    /// Print the whole job's output
    #[arg(long)]
    pub(crate) log: bool,
    /// Keep streaming output until it finishes
    #[arg(long, short)]
    pub(crate) follow: bool,
}

/// The queued jobs of a forge.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct ForgeJobs {
    /// The forge, such as github
    pub(crate) forge: String,
    /// Do it. Without this nothing changes
    #[arg(long)]
    pub(crate) yes: bool,
}
