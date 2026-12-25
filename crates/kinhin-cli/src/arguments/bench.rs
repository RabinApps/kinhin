//! The command line of `bench`.

use clap::Args;

/// What to measure, and how thoroughly.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Benchmark {
    /// boot, casual, xcode, large, toolchains or video (default: the first four)
    #[arg(value_name = "SUITE")]
    pub(crate) suites: Vec<String>,
    #[command(flatten)]
    pub(crate) scale: Scale,
    /// How often each runtime is started (1 to 10)
    #[arg(long, value_name = "N", allow_hyphen_values = true)]
    pub(crate) iterations: Option<String>,
    /// Only these runtimes: tart, appleContainer, docker, host or all
    #[arg(long, value_name = "NAME,…", value_delimiter = ',')]
    pub(crate) runtime: Vec<String>,
    #[command(flatten)]
    pub(crate) tools: Tools,
    /// Also measure this machine itself, where nothing is isolated
    #[arg(long)]
    pub(crate) include_host: bool,
    /// Time a shallow git clone of this https, ssh or git URL
    #[arg(long, value_name = "URL", allow_hyphen_values = true)]
    pub(crate) network: Option<String>,
    /// Copy this folder into the macOS guest and build it with Xcode
    #[arg(long, value_name = "PATH")]
    pub(crate) project: Option<String>,
    /// Keep the scratch folder of the run on this machine
    #[arg(long)]
    pub(crate) keep: bool,
    #[command(flatten)]
    pub(crate) fleet: Shared,
    /// Machine-readable output on stdout: the report
    #[arg(long)]
    pub(crate) json: bool,
}

/// How much work there is.
#[derive(Args, Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Scale {
    /// Little data, one start each and no installs (default)
    #[arg(long, conflicts_with = "thorough")]
    pub(crate) quick: bool,
    /// More data, three starts each, and the time that toolchains take to install
    #[arg(long)]
    pub(crate) thorough: bool,
}

/// What the toolchains suite measures. Each of these also selects it.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Tools {
    /// Only these tools or stacks
    #[arg(long, value_name = "ID,…", value_delimiter = ',')]
    pub(crate) toolchains: Vec<String>,
    /// Every tool that kinhin knows
    #[arg(long)]
    pub(crate) all_toolchains: bool,
}

/// What to do with a fleet that runs.
#[derive(Args, Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Shared {
    /// Do not wait for the jobs that run
    #[arg(long)]
    pub(crate) force: bool,
    /// Agree to pause it, without being asked
    #[arg(long)]
    pub(crate) yes: bool,
}
