//! The command line of `task`.

use clap::{Args, Subcommand};
use kinhin_config::duration_seconds;

/// What to do with the tasks.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum TaskCommand {
    /// Add a task to config.yaml
    Add(Box<AddTask>),
    /// Suggest a task for a script or a folder
    ///
    /// Prints an entry for tasks: in config.yaml, and on standard error the tools that it needs and what to look at. It
    /// runs nothing and changes nothing.
    Analyze {
        /// The file or folder
        #[arg(value_name = "FILE or FOLDER")]
        path: String,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Run a task once to see whether it can run here
    ///
    /// It first looks for each program that the task calls, where the task would run, and then runs the task. Exits 0 only
    /// when all are there and the run succeeded.
    Check {
        /// The name of a task, or a file or folder to make one of
        #[arg(value_name = "NAME, FILE or FOLDER")]
        task: String,
        /// How long it may take at most
        #[arg(long, value_name = "TIME", value_parser = seconds, default_value = "10m")]
        timeout: i64,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// List the tasks: when and where each runs, and how it went last
    List {
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Run a task now
    ///
    /// A daemon is asked to run it. Without one it runs here, and its output is shown; then this exits 0 only when it
    /// succeeded.
    Run {
        /// The name of the task
        name: String,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Show the log of a run
    Logs {
        /// The name of the task
        name: String,
        /// The run, by its id or the start of it, instead of the last one
        #[arg(long, value_name = "ID")]
        run: Option<String>,
        /// Only so many lines, the last ones
        #[arg(long, value_name = "N")]
        tail: Option<usize>,
        /// Machine-readable output on stdout, with the whole log
        #[arg(long)]
        json: bool,
    },
    /// List the last runs of a task, or of all
    History {
        /// The name of the task
        name: Option<String>,
        /// How many runs
        #[arg(long, value_name = "N", default_value_t = 20)]
        limit: usize,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Let the schedule of a task start it again
    Enable {
        /// The name of the task
        name: String,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Keep the schedule of a task from starting it
    Disable {
        /// The name of the task
        name: String,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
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

impl TaskCommand {
    pub(crate) fn is_json(&self) -> bool {
        match self {
            Self::Add(task) => task.json,
            Self::Analyze { json, .. }
            | Self::Check { json, .. }
            | Self::List { json }
            | Self::Run { json, .. }
            | Self::Logs { json, .. }
            | Self::History { json, .. }
            | Self::Enable { json, .. }
            | Self::Disable { json, .. } => *json,
            Self::SetSecret { .. } | Self::Secrets { .. } => false,
        }
    }
}

/// A task as the command line describes it. What the values mean is checked with the config.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct AddTask {
    /// Its name
    pub(crate) name: String,
    /// The command, or the path of a script
    #[arg(long, value_name = "COMMAND", allow_hyphen_values = true)]
    pub(crate) run: String,
    /// Run it at the times of this cron expression, such as "0 3 * * *"
    #[arg(long, value_name = "EXPRESSION")]
    pub(crate) cron: Option<String>,
    /// The time zone of --cron, such as Europe/London, instead of that of this machine
    #[arg(long, value_name = "ZONE")]
    pub(crate) timezone: Option<String>,
    /// Run it again and again, such as every 6h
    #[arg(long, value_name = "TIME", value_parser = seconds)]
    pub(crate) every: Option<i64>,
    /// What runs it: tart, container, docker or sandboxed
    #[arg(long)]
    pub(crate) runtime: Option<String>,
    /// The image of its VM or container
    #[arg(long)]
    pub(crate) image: Option<String>,
    /// How far it is kept from this machine: strict, shared or none
    #[arg(long, value_name = "LEVEL")]
    pub(crate) isolation: Option<String>,
    /// What the sandbox allows: generic, node or xcode
    #[arg(long)]
    pub(crate) profile: Option<String>,
    /// How long a run may take, such as 30m
    #[arg(long, value_name = "TIME", value_parser = seconds)]
    pub(crate) timeout: Option<i64>,
    /// How often to try again after a run that failed
    #[arg(long, value_name = "N")]
    pub(crate) retries: Option<i64>,
    /// When it is due while it still runs: forbid, queue or allow
    #[arg(long, value_name = "POLICY")]
    pub(crate) concurrency: Option<String>,
    /// When it was due while kinhin did not run: skip or run-once
    #[arg(long, value_name = "POLICY")]
    pub(crate) missed: Option<String>,
    /// An environment variable. Can be given more than once
    #[arg(long, value_name = "NAME=VALUE", value_parser = pair)]
    pub(crate) env: Vec<(String, String)>,
    /// A stored secret that it gets as a file. Can be given more than once
    #[arg(long, value_name = "NAME=ITEM", value_parser = pair)]
    pub(crate) secret: Vec<(String, String)>,
    /// A stored secret that it gets as a file and an environment variable. Can be given more than once
    #[arg(long, value_name = "NAME=ITEM", value_parser = pair)]
    pub(crate) env_secret: Vec<(String, String)>,
    /// A host that it may reach. Can be given more than once
    #[arg(long, value_name = "HOST")]
    pub(crate) network: Vec<String>,
    /// Files to keep after a run, such as "reports/*.xml". Can be given more than once
    #[arg(long, value_name = "PATTERN")]
    pub(crate) artifact: Vec<String>,
    /// Let the sandbox look into its https connections
    #[arg(long)]
    pub(crate) inspect_tls: bool,
    /// Send no alert when it fails or is missed
    #[arg(long)]
    pub(crate) no_notify: bool,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

fn seconds(text: &str) -> Result<i64, String> {
    let text = duration_seconds(text);
    text.ok_or_else(|| "use a number and a unit, such as 90s, 30m, 6h or 1d".to_owned())
}

fn pair(text: &str) -> Result<(String, String), String> {
    let pair = text.split_once('=').filter(|(name, _)| !name.is_empty());
    let pair = pair.ok_or_else(|| "use NAME=VALUE".to_owned());
    pair.map(|(name, value)| (name.to_owned(), value.to_owned()))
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
