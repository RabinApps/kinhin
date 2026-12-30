//! The command line of `relay` and `auth relay`.

use clap::{Args, Subcommand};

/// `relay`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Relay {
    /// The Kinhin Relay account, when there are several
    #[arg(long, value_name = "NAME", global = true)]
    pub(crate) account: Option<String>,
    #[command(subcommand)]
    pub(crate) command: RelayCommand,
}

/// What to do with this machine at its Relay.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RelayCommand {
    /// Which workspaces this machine takes jobs from
    Workspaces {
        /// Machine-readable output on stdout
        #[arg(long, global = true)]
        json: bool,
        #[command(subcommand)]
        change: Option<WorkspaceChange>,
    },
    /// Who may send it jobs
    Share {
        /// only-me or anyone. Without one, what holds now is shown
        choice: Option<String>,
    },
    /// Show or change its settings, which Relay keeps
    ///
    /// The keys are sharing (only-me or anyone), workspaces (ids with commas between them), cache-gb, cache-total-gb,
    /// cache-days, docker-cache-gb and local-network (on or off).
    Settings {
        /// The setting to change
        #[arg(requires = "value")]
        key: Option<String>,
        /// What to change it to
        value: Option<String>,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// A week of this machine's Relay jobs, or the steps of one job
    Jobs(RelayJobs),
    /// Tell the people behind Kinhin Relay something
    Feedback {
        /// What to say
        message: Vec<String>,
        /// What it is about
        #[arg(
            long,
            value_name = "NAME",
            default_value = "other",
            value_parser = ["bug", "confusing", "feature_request", "other"]
        )]
        category: String,
    },
}

/// Another choice of workspaces.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum WorkspaceChange {
    /// Take jobs from this one too
    Add {
        /// Its name or id
        name: String,
    },
    /// Take no more jobs from this one
    Remove {
        /// Its name or id
        name: String,
    },
}

/// `relay jobs`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct RelayJobs {
    /// The number of one job, which is shown as JSON. Those of Gitea and GitLab are below zero
    #[arg(allow_negative_numbers = true)]
    pub(crate) id: Option<i64>,
    /// How many at most
    #[arg(long, value_name = "N")]
    pub(crate) limit: Option<i64>,
    /// Those that finished before this time, in milliseconds since 1970
    #[arg(long, value_name = "MS")]
    pub(crate) before: Option<i64>,
    /// Those that finished after this time, in milliseconds since 1970
    #[arg(long, value_name = "MS")]
    pub(crate) since: Option<i64>,
    /// Those of this repository
    #[arg(long, value_name = "OWNER/NAME")]
    pub(crate) repo: Option<String>,
    /// Those of this workflow
    #[arg(long, value_name = "NAME")]
    pub(crate) workflow: Option<String>,
    /// Those that ended like this, such as success or failure
    #[arg(long, value_name = "RESULT")]
    pub(crate) result: Option<String>,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// `auth relay`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct SignInToRelay {
    /// The address of a Relay other than the hosted one
    #[arg(long, value_name = "URL")]
    pub(crate) server: Option<String>,
    /// The name of the account to add, or to sign in again
    #[arg(long, value_name = "NAME", default_value = "relay")]
    pub(crate) account: String,
    /// Only show the address to approve it at
    #[arg(long)]
    pub(crate) no_browser: bool,
}

impl RelayCommand {
    pub(super) const fn is_json(&self) -> bool {
        match self {
            Self::Workspaces { json, .. } | Self::Settings { json, .. } => *json,
            Self::Jobs(jobs) => jobs.json,
            Self::Share { .. } | Self::Feedback { .. } => false,
        }
    }
}
