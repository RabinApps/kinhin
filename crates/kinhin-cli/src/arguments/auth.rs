//! The command line of `auth`.

use clap::{Args, Subcommand};
use kinhin_domain::ForgeId;

use super::{Format, SignInToRelay};

/// What to do with the accounts and their tokens. `auth` alone is `auth set`.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum AuthCommand {
    /// Store the token of an account, or another one
    ///
    /// Without a forge and an account this is the GitHub token. Without --token-stdin the token is read from a hidden
    /// prompt, after a list of the permissions it needs. A token is never an argument: those end up in the history of
    /// the shell.
    Set(SetToken),
    /// Add an account to the config
    ///
    /// Pick exactly one forge. Without --token-stdin store the token afterwards with `kinhin auth set --account NAME`.
    Add(AddAccount),
    /// List the accounts and whether their tokens are stored
    List {
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Remove an account and its token
    Remove {
        /// The name of the account
        name: String,
    },
    /// Check that every stored token can be read
    ///
    /// Where the system asks before a program gets a token, it asks now.
    Repair,
    /// Check that stored tokens exist and work
    ///
    /// With --json: what is stored for every forge, or for the one account, without asking a forge. Exits 0 when every
    /// account that is shown has a token, 1 until then.
    Status(TokenStatus),
    /// Sign this machine in to Kinhin Relay, which then sends it GitHub Actions jobs
    ///
    /// It shows a code to approve in the browser, adds the account to the config and stores the token of the machine.
    Relay(SignInToRelay),
    /// Remove a stored token
    Clear(TokenTarget),
}

/// `auth set`.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct SetToken {
    #[command(flatten)]
    pub(crate) target: TokenTarget,
    /// Store the password of the Windows in the Hyper-V VMs instead of a token
    #[arg(long, conflicts_with_all = ["forge", "account"])]
    pub(crate) hyperv: bool,
    /// Read the token from standard input, for scripts and password managers
    #[arg(long)]
    pub(crate) token_stdin: bool,
}

/// `auth add`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct AddAccount {
    /// The name of the account
    pub(crate) name: String,
    #[command(flatten)]
    pub(crate) forge: ForgeFlag,
    /// What it covers: an organization or owner/name. The forge decides the form
    #[arg(long, value_name = "S")]
    pub(crate) scope: Option<String>,
    /// The address of a server of your own
    #[arg(long, value_name = "URL")]
    pub(crate) instance: Option<String>,
    /// Read the token from standard input
    #[arg(long)]
    pub(crate) token_stdin: bool,
}

/// `auth status`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct TokenStatus {
    #[command(flatten)]
    pub(crate) target: TokenTarget,
    #[command(flatten)]
    pub(crate) format: Format,
}

/// Whose token it is about.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct TokenTarget {
    #[command(flatten)]
    pub(crate) forge: ForgeFlag,
    /// The name of an account of the config
    #[arg(long, value_name = "NAME")]
    pub(crate) account: Option<String>,
}

/// One flag for each forge, of which there can be one.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
#[group(id = "forge", multiple = false)]
#[allow(clippy::struct_excessive_bools, reason = "clap lets only one of them be set")]
pub(crate) struct ForgeFlag {
    /// GitHub
    #[arg(long)]
    github: bool,
    /// Gitea
    #[arg(long)]
    gitea: bool,
    /// Forgejo
    #[arg(long)]
    forgejo: bool,
    /// GitLab
    #[arg(long)]
    gitlab: bool,
    /// Buildkite
    #[arg(long)]
    buildkite: bool,
    /// Azure DevOps
    #[arg(long)]
    azuredevops: bool,
    /// Bitbucket
    #[arg(long)]
    bitbucket: bool,
    /// Kinhin Relay (`kinhin auth relay` signs in and adds the account)
    #[arg(long)]
    kinhin_relay: bool,
}

impl ForgeFlag {
    /// The forge that was picked.
    pub(crate) fn forge(self) -> Option<ForgeId> {
        let flags = [
            (self.github, ForgeId::GitHub),
            (self.gitea, ForgeId::Gitea),
            (self.forgejo, ForgeId::Forgejo),
            (self.gitlab, ForgeId::GitLab),
            (self.buildkite, ForgeId::Buildkite),
            (self.azuredevops, ForgeId::AzureDevOps),
            (self.bitbucket, ForgeId::Bitbucket),
            (self.kinhin_relay, ForgeId::KinhinRelay),
        ];
        flags.into_iter().find_map(|(is_set, forge)| is_set.then_some(forge))
    }
}

impl AuthCommand {
    pub(super) const fn is_json(&self) -> bool {
        match self {
            Self::List { json } => *json,
            Self::Status(status) => status.format.json,
            Self::Set(_) | Self::Add(_) | Self::Remove { .. } | Self::Repair | Self::Relay(_) | Self::Clear(_) => false,
        }
    }
}
