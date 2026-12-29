//! `recipe` on the command line. `CommandCatalog+Recipe`.

#![allow(
    clippy::doc_markdown,
    reason = "clap shows these comments as help, where a link in brackets is only noise"
)]

use clap::{ArgGroup, Args, Subcommand};

/// What to do with the recipes of a Kinhin Pro workspace.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum RecipeCommand {
    /// Save what an image is made from (experimental)
    ///
    /// Saves the base image and its digest, the toolchains, the labels and the text of the setup script. Everybody in the
    /// workspace can read a recipe, so one that seems to hold a secret is refused.
    ///
    /// Without --with-image no image is uploaded. With it, every layer of the local image is searched first. One with Apple
    /// software, such as an iOS SDK or Xcode, is always refused.
    Save(SaveRecipe),
    /// List the recipes in a workspace (experimental)
    #[command(visible_alias = "ls")]
    List {
        #[command(flatten)]
        place: Place,
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
    },
    /// Print a recipe with its whole setup script (experimental)
    Show(ShowRecipe),
    /// Set up a recipe's image on this machine (experimental)
    ///
    /// Prints the recipe and asks before it writes anything: its script runs with administrator rights in the image. Without a
    /// terminal it needs --yes. Then it stores the script and adds the image to the config.
    Use(UseRecipe),
    /// Delete a recipe with every version of it (experimental)
    ///
    /// Images already built from it stay. Without a terminal it needs --yes.
    #[command(visible_alias = "rm")]
    Delete(DeleteRecipe),
    /// Sign in to Kinhin Pro with your browser (experimental)
    ///
    /// Prints a link and a code. Approve it in a browser on any device; this also works over SSH. The sign-in lasts 7 days and
    /// is stored for that server only. A token in `KINHIN_PRO_TOKEN` is used instead of a stored one, and is only ever sent to
    /// https://pro.kinhin.dev or to a server on this machine.
    Login(LogIn),
    /// Sign out of Kinhin Pro (experimental)
    Logout(Site),
}

impl RecipeCommand {
    pub(crate) const fn is_json(&self) -> bool {
        match self {
            Self::Save(SaveRecipe { json, .. }) | Self::List { json, .. } | Self::Show(ShowRecipe { json, .. }) => {
                *json
            }
            Self::Use(_) | Self::Delete(_) | Self::Login(_) | Self::Logout(_) => false,
        }
    }
}

/// Where the recipes are.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Place {
    /// Which workspace; needed only when you belong to more than one
    #[arg(long, value_name = "ID")]
    pub(crate) workspace: Option<String>,
    /// Another Kinhin Pro server than https://pro.kinhin.dev
    #[arg(long, value_name = "URL")]
    pub(crate) server: Option<String>,
}

/// Where to sign in or out.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Site {
    /// Another Kinhin Pro server than https://pro.kinhin.dev
    #[arg(long, value_name = "URL")]
    pub(crate) server: Option<String>,
    /// The Relay that signs people in to that server. For Kinhin Pro's own it is https://relay.kinhin.dev
    #[arg(long, value_name = "URL")]
    pub(crate) relay: Option<String>,
}

/// `recipe save`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
#[command(group = ArgGroup::new("which"))]
#[allow(clippy::struct_excessive_bools, reason = "each is a flag of its own")]
pub(crate) struct SaveRecipe {
    /// What to call the recipe
    #[arg(value_name = "NAME")]
    pub(crate) name: String,
    /// The Tart image of this name in `images:`. Without a flag it is the main Tart image
    #[arg(long, value_name = "NAME", group = "which")]
    pub(crate) image: Option<String>,
    /// The image for Apple containers
    #[arg(long, group = "which")]
    pub(crate) container: bool,
    /// The image of this pool in `container.pools`
    #[arg(long, value_name = "NAME", requires = "container")]
    pub(crate) pool: Option<String>,
    /// The Docker image
    #[arg(long, group = "which")]
    pub(crate) docker: bool,
    /// What a Tart base runs, when its name does not tell
    #[arg(long, value_name = "SYSTEM", value_parser = ["macos", "linux"], ignore_case = true, conflicts_with_all = ["container", "docker"])]
    pub(crate) guest: Option<String>,
    /// Also upload the finished image. Only with --container and --docker
    #[arg(long)]
    pub(crate) with_image: bool,
    /// Save even when the recipe or the image seems to hold secrets
    #[arg(long)]
    pub(crate) allow_secrets: bool,
    /// Save over a newer version that somebody else saved
    #[arg(long)]
    pub(crate) force: bool,
    #[command(flatten)]
    pub(crate) place: Place,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// `recipe show`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct ShowRecipe {
    /// The recipe
    #[arg(value_name = "NAME")]
    pub(crate) name: String,
    /// A version other than the latest
    #[arg(long, value_name = "N", value_parser = clap::value_parser!(u64).range(1..), conflicts_with = "versions")]
    pub(crate) version: Option<u64>,
    /// List the versions that are kept instead
    #[arg(long)]
    pub(crate) versions: bool,
    #[command(flatten)]
    pub(crate) place: Place,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// `recipe use`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct UseRecipe {
    /// The recipe
    #[arg(value_name = "NAME")]
    pub(crate) name: String,
    /// A version other than the latest
    #[arg(long, value_name = "N", value_parser = clap::value_parser!(u64).range(1..))]
    pub(crate) version: Option<u64>,
    /// The name of the image on this machine, instead of the recipe's
    #[arg(long = "as", value_name = "NAME")]
    pub(crate) local: Option<String>,
    /// Do not ask. The recipe is still printed
    #[arg(long)]
    pub(crate) yes: bool,
    /// Build the image right away
    #[arg(long)]
    pub(crate) build: bool,
    /// Download the finished image instead of building it
    #[arg(long, conflicts_with = "build")]
    pub(crate) download: bool,
    #[command(flatten)]
    pub(crate) place: Place,
}

/// `recipe delete`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct DeleteRecipe {
    /// The recipe
    #[arg(value_name = "NAME")]
    pub(crate) name: String,
    /// Delete only the finished image. The recipe stays
    #[arg(long)]
    pub(crate) image: bool,
    /// The image of a version other than the latest
    #[arg(long, value_name = "N", value_parser = clap::value_parser!(u64).range(1..), requires = "image")]
    pub(crate) version: Option<u64>,
    /// Do not ask
    #[arg(long)]
    pub(crate) yes: bool,
    #[command(flatten)]
    pub(crate) place: Place,
}

/// `recipe login`.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct LogIn {
    /// Taken only to refuse it in other words than those of clap, which repeat it: it may be a token.
    #[arg(hide = true)]
    pub(crate) words: Vec<String>,
    /// Store a token that you have already, such as a machine's, from standard input
    #[arg(long)]
    pub(crate) token_stdin: bool,
    #[command(flatten)]
    pub(crate) site: Site,
}
