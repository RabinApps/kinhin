//! The command line. `CommandCatalog` for the commands that are ported.

mod auth;
mod bench;
mod cleanup;
mod fleet;
mod image;
mod mobile;
#[cfg(test)]
mod parity;
mod recipe;
mod relay;
mod runtimes;
mod sandbox;
mod task;
mod toolchains;
mod update;
mod video;
mod workflow;

use std::ffi::OsString;
use std::path::PathBuf;

use clap::error::ErrorKind;
use clap::{ArgAction, Args, Parser, Subcommand};

use crate::failure::{Failure, USAGE};
use crate::output::Output;
pub(crate) use auth::{AddAccount, AuthCommand, SetToken, TokenStatus, TokenTarget};
pub(crate) use bench::Benchmark;
pub(crate) use cleanup::{CleanupArguments, CleanupParts};
pub(crate) use fleet::{ForgeJobs, Jobs, Pipeline, QueueCommand, Shown};
pub(crate) use image::{ImageCommand, Prepare};
pub(crate) use mobile::{ChosenFramework, MobileCommand, StartMobile};
pub(crate) use recipe::{DeleteRecipe, LogIn, Place, RecipeCommand, SaveRecipe, ShowRecipe, Site, UseRecipe};
pub(crate) use relay::{Relay, RelayCommand, RelayJobs, SignInToRelay, WorkspaceChange};
pub(crate) use runtimes::{RouteCommand, Runtimes, RuntimesCommand, Size};
pub(crate) use sandbox::SandboxCommand;
pub(crate) use task::{AddTask, SecretsCommand, TaskCommand};
pub(crate) use toolchains::{Detect, Toolchains, ToolchainsCommand};
pub(crate) use update::Update;
pub(crate) use video::{
    AddMusic, Amount, BuildVideo, CheckVideo, ChosenCi, Ci, Look, MusicCommand, Project, RecordWindow, SearchMusic,
    ShowProject, StartVideo, ThemeCommand, VideoCommand,
};
pub(crate) use workflow::{RouteWorkflow, TestWorkflow, WorkflowCommand};

/// Run and control kinhin's fleet of CI runners.
///
/// This is an early version of kinhin in Rust. It runs jobs of GitHub, GitLab, Gitea, Forgejo, Buildkite, Azure
/// DevOps, Bitbucket and Kinhin Relay, so far only in Docker containers or, for GitHub, Gitea and Forgejo, on this machine itself, and has
/// only the commands below. The kinhin that is released has the rest.
#[derive(Debug, Parser)]
#[command(
    name = "kinhin",
    version,
    disable_help_subcommand = true,
    disable_version_flag = true
)]
pub(crate) struct Arguments {
    /// Print the version
    // Not the `-V` of clap: `-v` is what Swift's command takes.
    #[arg(short = 'v', long, action = ArgAction::Version)]
    version: Option<bool>,
    /// Without one, how far the setup is and what comes next is shown.
    #[command(subcommand)]
    pub(crate) command: Option<Command>,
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
    ///
    /// With --relay or `KINHIN_RELAY_URL` it first signs this machine in to that Kinhin Relay, unless it is.
    Start {
        /// The address of a Kinhin Relay to take jobs from
        #[arg(long, value_name = "URL")]
        relay: Option<String>,
    },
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
    /// Live status view (refreshes every 2s)
    Watch,
    /// Live jobs and steps of the VMs that are busy
    ///
    /// Needs a running daemon. With no VM, every busy VM is shown.
    #[command(alias = "pipelines")]
    Pipeline(Pipeline),
    /// Running and queued jobs, and where each came from
    ///
    /// Queued jobs are listed first in, first out: the job the forge created first is #1. `kinhin queue` is the same as
    /// --queued. Exits 0 when a daemon answers, 1 when none is running.
    Jobs(Jobs),
    /// The queued jobs, oldest first, with their forge
    ///
    /// Same as `kinhin jobs --queued`. Exits 0 when a daemon answers, 1 when none is running.
    ///
    /// `next ID` pins a queued job: that job's runtime gets priority for the next VM when it can take one, but the forge
    /// still decides which job a free runner takes. A pin lasts until the job leaves the queue or the daemon restarts. Pinned
    /// jobs are ordered: the first one's runtime gets priority, then the second's; `next ID --at N` places or moves a job.
    #[command(hide = true, args_conflicts_with_subcommands = true)]
    Queue {
        #[command(flatten)]
        shown: Shown,
        #[command(subcommand)]
        command: Option<QueueCommand>,
    },
    /// Re-queue the fleet's queued jobs on a forge
    Requeue(ForgeJobs),
    /// Mark the fleet's queued jobs as skipped on a forge
    Skip(ForgeJobs),
    /// Settings and jobs of this machine at its Kinhin Relay
    ///
    /// Needs an account of Kinhin Relay, which `kinhin auth relay` makes.
    Relay(Relay),
    /// Pools, capacity, budget, health and routes
    Runtimes(Runtimes),
    /// Check this machine, the config and the tokens
    ///
    /// Works without a daemon. Exits 0 when a fleet can run, 1 when something needs attention.
    Doctor {
        #[command(flatten)]
        format: Format,
        /// Also ask each forge whether it takes its token
        #[arg(long)]
        check_tokens: bool,
        /// Write one file for a bug report instead: the versions, this report, the config and the end of the log
        ///
        /// Credentials are masked. FILE is `kinhin-support-<time>.txt` in this folder unless you name one.
        #[arg(long, value_name = "FILE", num_args = 0..=1, conflicts_with_all = ["json", "quiet", "check_tokens"])]
        bundle: Option<Vec<PathBuf>>,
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
    /// Show how long the queue will take, or change the history that says so
    ///
    /// The daemon keeps how long finished jobs took in `eta.sqlite`, without credentials. That is off until `eta:` in
    /// config.yaml turns it on.
    Eta {
        #[command(flatten)]
        format: Format,
        #[command(subcommand)]
        command: Option<EtaCommand>,
    },
    /// Try the webhooks of `alerts:`, or store a token for them
    ///
    /// The daemon sends alerts while alerts.enabled is true. `test` works before that.
    Alerts {
        #[command(subcommand)]
        command: AlertsCommand,
    },
    /// Show what the daemon tells collectors about itself, and whether that arrives
    ///
    /// That is off until `telemetry:` in config.yaml turns it on. Exits 0 when it is off or works, 1 when something could
    /// not be sent lately.
    Telemetry {
        #[command(flatten)]
        format: Format,
        #[command(subcommand)]
        command: Option<TelemetryCommand>,
    },
    /// Store, check and remove the tokens and accounts of the forges
    ///
    /// `kinhin auth` alone is `kinhin auth set`.
    #[command(args_conflicts_with_subcommands = true)]
    Auth {
        #[command(flatten)]
        set: SetToken,
        #[command(subcommand)]
        command: Option<AuthCommand>,
    },
    /// Create the config file, check it, or move it to another machine
    #[command(args_conflicts_with_subcommands = true)]
    Config {
        /// Overwrite an existing config
        #[arg(long, hide = true)]
        force: bool,
        #[command(subcommand)]
        command: Option<ConfigCommand>,
    },
    /// Remove what kinhin keeps on this machine, for ever
    ///
    /// It shows what goes and asks twice. Exits 1 when something was left behind.
    Reset {
        /// How much: config, daemon or all, and on a Mac also sandbox
        #[arg(long)]
        scope: Option<String>,
        /// Do not ask
        #[arg(long)]
        yes: bool,
    },
    /// Remove what kinhin left behind: instances, images and downloads
    ///
    /// Without --yes it only shows what would go. It removes what kinhin has a record of, never something that just has such a
    /// name, and nothing while the fleet runs. Exits 1 when something stays that should go.
    Cleanup(CleanupArguments),
    /// Measure how fast runtimes, workloads and toolchains are here
    ///
    /// SUITE is boot, casual, xcode, large, toolchains or video. Without one, the first four run. A thorough run of all
    /// toolchains takes 15 to 30 minutes, and the video suite makes a short video in a container, so you have to ask for these
    /// two. A fleet that runs is paused meanwhile. Everything that a run makes is removed at its end, also when it fails or
    /// Ctrl-C ends it. Its report stays: the newest 20 do. Exits 1 when a suite or a toolchain failed.
    Bench(Benchmark),
    /// Make the image that the runners start from, keep it up to date, and clean up
    Image {
        #[command(subcommand)]
        command: ImageCommand,
    },
    /// Share image recipes between your machines (experimental)
    ///
    /// The service is not open yet, and these commands may change.
    #[command(hide = true)]
    Recipe {
        #[command(subcommand)]
        command: RecipeCommand,
    },
    /// Look at the sandbox that keeps tasks from this machine
    Sandbox {
        #[command(subcommand)]
        command: SandboxCommand,
    },
    /// Add, run and look at tasks, and store their secrets
    Task {
        #[command(subcommand)]
        command: TaskCommand,
    },
    /// Replace kinhin itself by the newest release
    ///
    /// It has to be newer, and the project's key has to vouch for it. What a package manager or the app installed is left to
    /// them. Exits 1 when --check finds a newer version, or when someone else has to install it.
    Update(Update),
    /// Report a bug or ask for a feature, in the browser
    ///
    /// It opens the page on GitHub and sends nothing. `kinhin doctor --bundle` writes a file to attach.
    Issue {
        /// Print the address instead of opening it
        #[arg(long)]
        print: bool,
        /// Machine-readable output on stdout: the address, and nothing opens
        #[arg(long)]
        json: bool,
    },
    /// Show which toolchains the jobs of each project find, and all that can be installed
    Toolchains(Toolchains),
    /// Make a narrated video of your product from a config
    ///
    /// A video is one YAML or JSON file in .kinhin/videos/: scenes, a voice-over, music, captions, a theme. Without a command
    /// it builds the only one that is there.
    Video {
        #[command(subcommand)]
        command: Option<VideoCommand>,
    },
    /// Set up fastlane store releases for a mobile app
    Mobile {
        #[command(subcommand)]
        command: MobileCommand,
    },
    /// Run the jobs of a GitHub Actions workflow file on this machine, or route them to a runtime
    Workflow {
        #[command(subcommand)]
        command: WorkflowCommand,
    },
    /// Check in a new process which stored tokens a daemon can read
    ///
    /// The answer is JSON. No token is shown and macOS does not ask you. Exits 0 when all can be read, 1 when one cannot, and
    /// 2 when there is nothing to check.
    #[command(hide = true)]
    KeychainVerify,
    /// Serve kinhin to an agent: the Model Context Protocol on standard input and output
    ///
    /// The tools answer with the --json documents of the commands and can pause, resume and stop the fleet. Nothing that
    /// cannot be undone or takes a token is among them.
    Mcp,
    /// Support kinhin's development
    #[command(alias = "sponsor")]
    Support,
    /// Print the version
    Version,
    /// Show the first-run checklist, under its older name
    #[command(hide = true)]
    SetupStatus(Format),
    /// Show what a new setup still lacks, and install it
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

/// What to know about telemetry.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum TelemetryCommand {
    /// Where it goes, and what could not be sent
    Status(Format),
}

impl TelemetryCommand {
    pub(crate) const fn format(self) -> Format {
        let Self::Status(format) = self;
        format
    }
}

/// What to do with the history of finished jobs.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum EtaCommand {
    /// Show the history's state and when the queue will be clear
    Status(Format),
    /// Forget how long finished jobs took
    ///
    /// `kinhin eta rebuild` finds what the forges still know.
    Clear(EtaChange),
    /// Look for finished jobs that are not in the history
    ///
    /// Use it after `eta:` was turned on.
    Rebuild(EtaChange),
}

/// How the history changes.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct EtaChange {
    /// Do it. Without this nothing changes
    #[arg(long)]
    pub(crate) yes: bool,
    #[command(flatten)]
    pub(crate) format: Format,
}

impl EtaCommand {
    const fn format(self) -> Format {
        match self {
            Self::Status(format) => format,
            Self::Clear(change) | Self::Rebuild(change) => change.format,
        }
    }
}

/// What to do with the webhooks.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum AlertsCommand {
    /// Send a test alert through the configured webhooks
    ///
    /// It ignores the `events` of a webhook. Exits 3 when there is no webhook, or none with the name, and 4 when one
    /// does not take the message.
    Test {
        /// Only this webhook (default: every one)
        #[arg(long, value_name = "NAME")]
        webhook: Option<String>,
    },
    /// Store the bearer token of a webhook
    ///
    /// NAME is the webhook's `headers_keychain`. Without --token-stdin the token is read from a hidden prompt.
    SetToken {
        /// The `headers_keychain` of the webhook
        name: String,
        /// Read the token from standard input
        #[arg(long)]
        token_stdin: bool,
    },
}

/// What to do with the config file.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ConfigCommand {
    /// Write a starter config file
    Init {
        /// Overwrite an existing config
        #[arg(long)]
        force: bool,
    },
    /// Check the config without starting anything
    ///
    /// Exits 3 when it does not load, or has no accounts yet.
    Validate {
        /// Check this file instead of the config of this machine
        #[arg(allow_negative_numbers = true)]
        file: Option<PathBuf>,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Translate the keys of an older kinhin to those of this one
    ///
    /// These are `repo`, `gitea`, `forgejo`, `provision_script` and the cache in `toolchains`. Everything else stays as it
    /// is, and so does each comment. The new config goes to standard output, and what became of the keys to standard
    /// error.
    Migrate {
        /// Replace the config. It is kept as config.yaml.bak
        #[arg(long)]
        write: bool,
    },
    /// Export the config for another machine
    ///
    /// Tokens are not in it. The address of a webhook gives access too, so it is cut out: write it in again before the
    /// import.
    Export {
        /// Where to write it (default, and `-`: standard output)
        file: Option<PathBuf>,
        /// Overwrite FILE
        #[arg(long)]
        force: bool,
    },
    /// Import a config from another machine
    ///
    /// It is checked first. Settings that run code or name a server are listed for you to look at, and the tokens that are
    /// missing here. Without --yes a config that is there already stays.
    Import {
        /// The config to import, or `-` to read standard input
        file: Option<PathBuf>,
        /// Replace the config that is there. It is kept as config.yaml.bak
        #[arg(long)]
        yes: bool,
    },
    /// Have the daemon use the config file as it is now
    ///
    /// It asks first when the fleet runs. Jobs and their instances go on. A config that would end one is refused, and so is
    /// one that does not load: the daemon then goes on with the config it has. Exits 1 when no daemon runs.
    Reload {
        /// Do not ask
        #[arg(long)]
        yes: bool,
    },
}

/// What to do for a new setup.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum SetupCommand {
    /// Show the first-run checklist
    ///
    /// Exits 0 when ready, 1 while something needs attention.
    Status(Format),
    /// Install a missing prerequisite
    Repair {
        #[command(subcommand)]
        target: RepairTarget,
    },
}

/// What can be installed.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RepairTarget {
    /// Install the runner agent for host runs
    ///
    /// Host runs are unisolated: a job runs on this machine as your user and can read its files. On Linux and Windows
    /// it can also read kinhin's tokens. Each forge in the config has an agent of its own, which comes from the maker of
    /// that forge and has to have the SHA-256 that its release publishes. One that is installed already is kept.
    HostAgent,
    /// Install Docker
    ///
    /// On a Mac with Homebrew. On Ubuntu it shows the sudo commands and asks before it runs them. On other distributions and
    /// on Windows it says where to get it.
    Docker {
        /// How to install it on a Mac: desktop, orbstack or colima (default: the first that the Mac supports)
        #[arg(long)]
        method: Option<String>,
        /// On Linux, run the commands without asking
        #[arg(long)]
        yes: bool,
    },
    /// Install Apple container and its service
    ///
    /// It comes from Homebrew, and needs Apple silicon and macOS 26 or later.
    Container,
    /// Install tart for macOS VMs, and Softnet, which keeps them apart
    ///
    /// They come from Homebrew, and need Apple silicon and macOS 26 or later. Softnet has to run as root: this shows the
    /// command for that and does not run it.
    Tart,
}

/// What to do with the daemon as a service, which runs at login. `DaemonCommand` of the catalog.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ServiceCommand {
    /// Install and start the daemon as a service of yours: with launchd on macOS, with systemd on Linux, with the Task
    /// Scheduler on Windows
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

impl Format {
    /// Of a command and one below it, either can have the flags.
    pub(crate) const fn or(self, other: Self) -> Self {
        Self {
            json: self.json || other.json,
            quiet: self.quiet || other.quiet,
        }
    }
}

impl Command {
    pub(crate) fn is_json(&self) -> bool {
        match self {
            Self::Status(format)
            | Self::Stop(format)
            | Self::Pause(format)
            | Self::Resume(format)
            | Self::Doctor { format, .. }
            | Self::SetupStatus(format)
            | Self::Setup {
                command: SetupCommand::Status(format),
            }
            | Self::Heal { format, .. } => format.json,
            Self::Eta { format, command } => format.or(command.map(EtaCommand::format).unwrap_or_default()).json,
            Self::Telemetry { format, command } => {
                format
                    .or(command.map(TelemetryCommand::format).unwrap_or_default())
                    .json
            }
            Self::Pipeline(pipeline) => pipeline.json,
            Self::Jobs(Jobs { shown, .. }) | Self::Queue { shown, .. } => shown.json,
            Self::Relay(relay) => relay.command.is_json(),
            Self::Runtimes(runtimes) => runtimes.is_json(),
            Self::Toolchains(toolchains) => toolchains.is_json(),
            Self::Update(update) => update.json,
            Self::Cleanup(cleanup) => cleanup.json,
            Self::Bench(asked) => asked.json,
            Self::Issue { json, .. } => *json,
            Self::Image { command } => command.is_json(),
            Self::Recipe { command } => command.is_json(),
            Self::Sandbox { command } => command.is_json(),
            Self::Task { command } => command.is_json(),
            Self::Video { command } => command.as_ref().is_some_and(VideoCommand::is_json),
            Self::Workflow { command } => command.is_json(),
            Self::Auth { command, .. } => command.as_ref().is_some_and(AuthCommand::is_json),
            Self::Config { command, .. } => matches!(command, Some(ConfigCommand::Validate { json: true, .. })),
            Self::Daemon { .. }
            | Self::Start { .. }
            | Self::Logs { .. }
            | Self::Watch
            | Self::Requeue(_)
            | Self::Skip(_)
            | Self::Mcp
            | Self::Mobile { .. }
            | Self::Support
            | Self::Alerts { .. }
            | Self::Reset { .. }
            | Self::KeychainVerify
            | Self::Version
            | Self::Setup {
                command: SetupCommand::Repair { .. },
            } => false,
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
    // What Swift runs to check the Keychain, and scripts may too.
    let is_old_verify = arguments.iter().skip(1).eq(["--keychain-verify"]);
    let in_other_words: Vec<OsString>;
    let arguments = if is_old_verify {
        &["kinhin".into(), "keychain-verify".into()][..]
    } else if let [program, help, command @ ..] = arguments
        && help == "help"
    {
        // `kinhin help status` is `kinhin status --help`. That of clap would also be below each command.
        in_other_words = [std::slice::from_ref(program), command, &["--help".into()]].concat();
        &in_other_words
    } else {
        arguments
    };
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
