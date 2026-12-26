//! The command line of `workflow`.

use std::path::PathBuf;

use clap::{Args, Subcommand};

/// What to do with a workflow file.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum WorkflowCommand {
    /// Run the scripts of a workflow in Docker before you push it
    ///
    /// Each job gets a closed container with a copy of the project's folder. What its steps write stays there and goes with
    /// it. No daemon and no token is used.
    ///
    /// Matrix jobs, other `uses:` actions than checkout and `if:` conditions that kinhin does not know are skipped. The
    /// result is then "partial".
    ///
    /// Exits 0 when all passed, 1 when a job failed or the result is partial, 3 when something is wrong with the file, and 4
    /// when there is no container.
    Test(TestWorkflow),
    /// Route a workflow's jobs to a runtime
    ///
    /// RUNTIME is tart, appleContainer, docker, hyperV or host. It edits the workflow's runs-on: labels and nothing else of the file;
    /// ${{ }} and mapping forms are refused. When precedence needs it, it also adds an owner/repo@Workflow route to the config.
    ///
    /// With container.pools:, --pool NAME adds that pool's kinhin-container-NAME label; without it the job lands in the pool
    /// that its labels select.
    Route(RouteWorkflow),
}

impl WorkflowCommand {
    pub(crate) const fn is_json(&self) -> bool {
        match self {
            Self::Test(test) => test.json,
            Self::Route(route) => route.json,
        }
    }
}

/// Which workflow is routed, and where.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
#[command(override_usage = "kinhin workflow route [OPTIONS] <FILE|NAME> <RUNTIME>")]
pub(crate) struct RouteWorkflow {
    /// The file or the name of the workflow, and the runtime
    // One list, because Swift takes them in either order.
    #[arg(value_name = "FILE|NAME> <RUNTIME", hide = true)]
    pub(crate) words: Vec<String>,
    /// Route one job instead of every job
    #[arg(long, value_name = "NAME")]
    pub(crate) job: Option<String>,
    /// With appleContainer: route to one container.pools: entry
    #[arg(long, value_name = "NAME")]
    pub(crate) pool: Option<String>,
    /// Print what would change; write nothing
    #[arg(long)]
    pub(crate) dry_run: bool,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
    /// Required for host (jobs run unisolated on this machine)
    #[arg(long)]
    pub(crate) consent: bool,
}

/// Which workflow is tested, and how.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct TestWorkflow {
    /// The file, or the only workflow in .github/workflows of this folder
    pub(crate) file: Option<PathBuf>,
    /// Run only this job, without those that it needs
    #[arg(long, value_name = "NAME")]
    pub(crate) job: Option<String>,
    /// Only list the jobs
    #[arg(long)]
    pub(crate) list: bool,
    /// Accept a partial result with exit code 0. A failed job still exits 1
    #[arg(long)]
    pub(crate) lenient: bool,
    /// Machine-readable output on stdout: the report, instead of what the steps print
    #[arg(long)]
    pub(crate) json: bool,
}
