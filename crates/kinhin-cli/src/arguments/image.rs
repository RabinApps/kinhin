//! `image` on the command line. `CommandCatalog+Images`, for Docker.

use clap::{Args, Subcommand};

/// What to do with images.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ImageCommand {
    /// Make the image that the runners start from, with the runner agent of each forge that has a token
    ///
    /// The image from before stays in use until the new one is finished.
    Prepare(Prepare),
    /// Show which version of an image its registry has now, to fix `base_image` to it
    Digest {
        /// Such as ubuntu:24.04
        #[arg(value_name = "REFERENCE", required_unless_present = "named")]
        reference: Option<String>,
        /// The same as REFERENCE
        #[arg(long = "ref", id = "named", value_name = "REFERENCE", conflicts_with = "reference")]
        named: Option<String>,
    },
    /// Look for a newer version of what the image is made from
    Update {
        /// Only say so, which is also what happens without a flag
        #[arg(long, conflicts_with = "apply")]
        check: bool,
        /// Make the image again when there is a newer version
        #[arg(long)]
        apply: bool,
        /// This image, also when `image_updates.mode` is off
        #[arg(long, value_name = "NAME", conflicts_with = "all")]
        image: Option<String>,
        /// Every image, which is also what happens without a name
        #[arg(long)]
        all: bool,
    },
    /// Show the images on this machine and who uses them
    List {
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
        /// Only of this runtime. This version of kinhin only knows docker
        #[arg(long, value_name = "RUNTIME", value_parser = ["docker"])]
        runtime: Vec<String>,
    },
    /// Remove images by name
    Delete {
        /// The images
        #[arg(value_name = "NAME", required = true)]
        names: Vec<String>,
        /// Do it. Without this it only shows what would go
        #[arg(long)]
        yes: bool,
    },
    /// Remove the images that kinhin made and nothing needs any more
    Prune {
        /// Do it. Without this it only shows what would go
        #[arg(long)]
        yes: bool,
    },
}

impl ImageCommand {
    pub(crate) const fn is_json(&self) -> bool {
        matches!(self, Self::List { json: true, .. })
    }
}

/// How to make an image. A flag wins over the config.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct Prepare {
    /// Make a Docker image. This version of kinhin makes no others
    #[arg(long, required = true)]
    pub(crate) docker: bool,
    /// What to make it from: a Debian or Ubuntu image
    #[arg(long, value_name = "IMAGE")]
    pub(crate) docker_image: Option<String>,
    /// The name of the new image
    #[arg(long, value_name = "NAME", default_value = kinhin_config::LINUX_IMAGE)]
    pub(crate) target: String,
    /// linux/arm64 or linux/amd64
    #[arg(long)]
    pub(crate) platform: Option<String>,
    /// A script that runs in the image last
    #[arg(long, value_name = "PATH")]
    pub(crate) provision_script: Option<String>,
    /// How long each step may take, such as 45m
    #[arg(long, value_name = "DURATION")]
    pub(crate) timeout: Option<String>,
}
