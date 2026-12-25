//! The command line of `toolchains`.

use std::path::PathBuf;

use clap::{Args, Subcommand};

/// Which toolchains the jobs of a repository find.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
#[command(args_conflicts_with_subcommands = true)]
pub(crate) struct Toolchains {
    /// Machine-readable output on stdout
    #[arg(long, conflicts_with = "project")]
    pub(crate) json: bool,
    /// Only what this repository gets, and the name of its image
    #[arg(long, value_name = "OWNER/NAME")]
    pub(crate) project: Option<String>,
    /// Read the repository's own file at this branch or tag
    #[arg(long = "ref", value_name = "REF", requires = "project")]
    pub(crate) git_ref: Option<String>,
    #[command(subcommand)]
    pub(crate) command: Option<ToolchainsCommand>,
}

/// What to do with toolchains.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ToolchainsCommand {
    /// Add tools to an image and its running instances, no rebake
    ///
    /// Writes `toolchains:` in config.yaml and installs on the running instances as the guest's own user. Then adds them on
    /// top of the prepared image, so that new instances have them without a rebake.
    Add {
        /// Tools or stacks that `kinhin toolchains` lists
        #[arg(value_name = "ID[@VERSION]", required = true)]
        ids: Vec<String>,
        /// An `images:` entry, a `container.pools:` entry, `container` or `docker`
        #[arg(long, value_name = "NAME")]
        pool: Option<String>,
    },
    /// Propose the toolchains of the project in a folder, from its files
    ///
    /// Nothing of it is run. The proposal goes to stdout and the reasons to stderr, so that the output can go into a file.
    Detect(Detect),
    /// Compare what the files of your repositories need with what they get
    ///
    /// Reads each repository that `projects:` in config.yaml names on its forge. Nothing is cloned or changed.
    Inspect {
        /// Only this repository, with the reasons
        #[arg(long, value_name = "OWNER/NAME")]
        project: Option<String>,
        /// Read them at this branch or tag
        #[arg(long = "ref", value_name = "REF")]
        git_ref: Option<String>,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Show the images that were made for projects
    ListImages,
    /// Print the `kinhin-toolchain` command that jobs find in every Linux image
    Helper {
        /// For Linux, the only system whose images have it
        #[arg(long, required = true)]
        linux: bool,
    },
    /// Remove the downloads that `toolchain_cache:` in config.yaml does not allow
    ///
    /// The daemon does so once a day, unless that says `auto_prune: false`. No image and no VM is touched.
    Prune {
        /// Only show what would go
        #[arg(long)]
        dry_run: bool,
    },
}

/// Where to look, and what to do with the proposal.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Detect {
    /// The folder of the project
    #[arg(value_name = "PATH", default_value = ".")]
    pub(crate) path: PathBuf,
    /// Machine-readable output on stdout
    #[arg(long, conflicts_with = "write")]
    pub(crate) json: bool,
    /// Write it to .kinhin/config.yml in that folder
    #[arg(long)]
    pub(crate) write: bool,
    /// Also when the project has such a file
    #[arg(long, requires = "write")]
    pub(crate) force: bool,
}

impl Toolchains {
    pub(crate) fn is_json(&self) -> bool {
        let of_command = |command: &ToolchainsCommand| match command {
            ToolchainsCommand::Detect(detect) => detect.json,
            ToolchainsCommand::Inspect { json, .. } => *json,
            ToolchainsCommand::Add { .. }
            | ToolchainsCommand::ListImages
            | ToolchainsCommand::Helper { .. }
            | ToolchainsCommand::Prune { .. } => false,
        };
        self.json || self.command.as_ref().is_some_and(of_command)
    }
}
