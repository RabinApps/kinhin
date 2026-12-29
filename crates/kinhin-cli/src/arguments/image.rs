//! `image` on the command line. `CommandCatalog+Images`.

use std::path::PathBuf;

use clap::{Args, Subcommand};

/// What to do with images.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ImageCommand {
    /// Make the image that the runners start from, with the runner agent of each forge that has a token
    ///
    /// Without --docker or --container this is the image of the Tart VMs, which takes a Mac. The image from before stays in
    /// use until the new one is finished.
    Prepare(Box<Prepare>),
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
    /// Make an image again from the version of its base that it had before the newest one
    Rollback {
        /// This image. Without a name that of the VMs, or the first one in the config when no job runs in a VM
        #[arg(long, value_name = "NAME")]
        image: Option<String>,
    },
    /// Show the images on this machine and who uses them
    #[command(visible_alias = "ls")]
    List {
        /// Machine-readable output on stdout
        #[arg(long)]
        json: bool,
        /// Only of this runtime
        #[arg(long, value_name = "RUNTIME", value_parser = ["tart", "docker", "container"])]
        runtime: Vec<String>,
    },
    /// Remove images by name
    #[command(visible_alias = "rm")]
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
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Prepare {
    /// Make a Docker image
    #[arg(long, group = "for_containers", conflicts_with_all = ["image", "all", "source", "linux"])]
    pub(crate) docker: bool,
    /// The Tart image of this name in `images:`
    #[arg(long, value_name = "NAME", conflicts_with = "all")]
    pub(crate) image: Option<String>,
    /// Every Tart image in the config, one after the other. With --container that of every container pool
    #[arg(long, conflicts_with_all = ["source", "target"])]
    pub(crate) all: bool,
    /// What to make a Tart image from: a VM on this Mac, or an image in a registry
    #[arg(long, value_name = "NAME")]
    pub(crate) source: Option<String>,
    /// What to make a Docker image from: a Debian or Ubuntu image, or one with Windows Server Core
    #[arg(long, value_name = "IMAGE", requires = "docker")]
    pub(crate) docker_image: Option<String>,
    /// The name of the new image
    #[arg(long, value_name = "NAME")]
    pub(crate) target: Option<String>,
    /// linux/arm64 or linux/amd64, with --docker or --container, or windows/amd64 with --docker
    #[arg(long, requires = "for_containers")]
    pub(crate) platform: Option<String>,
    /// A script that runs in the image last
    #[arg(long, value_name = "PATH")]
    pub(crate) provision_script: Option<String>,
    /// How long each step may take, such as 45m
    #[arg(long, value_name = "DURATION")]
    pub(crate) timeout: Option<String>,
    #[command(flatten)]
    pub(crate) apple: AppleImage,
    #[command(flatten)]
    pub(crate) vm: LinuxVm,
    #[command(flatten)]
    pub(crate) disk: BaseDisk,
    #[command(flatten)]
    pub(crate) of: ProjectImage,
}

/// Making an image for Apple containers.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct AppleImage {
    /// Make an image for Apple containers, which takes a Mac
    #[arg(long, group = "for_containers", conflicts_with_all = ["image", "source", "linux"])]
    pub(crate) container: bool,
    /// The image of this pool in `container.pools`
    #[arg(long, value_name = "NAME", requires = "container", conflicts_with = "all")]
    pub(crate) pool: Option<String>,
    /// What to make it from: a Debian or Ubuntu image
    #[arg(long, value_name = "IMAGE", requires = "container")]
    pub(crate) container_image: Option<String>,
    /// Afterwards remove the VM that built it, with its cache
    #[arg(long, requires = "container")]
    pub(crate) clean_builder: bool,
}

/// Making the base disk of Hyper-V VMs.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct BaseDisk {
    /// Make the base disk of Hyper-V VMs, on Windows and in an elevated terminal. --target is the path of the new .vhdx file
    #[arg(
        long,
        requires_all = ["target", "windows_iso"],
        conflicts_with_all = ["for_containers", "image", "all", "source", "linux", "project", "timeout"]
    )]
    pub(crate) hyperv: bool,
    /// The installer of Windows for x64 that the disk is made from. kinhin does not come with one
    #[arg(long, value_name = "PATH", requires = "hyperv")]
    pub(crate) windows_iso: Option<PathBuf>,
    /// The edition in that installer, such as "Windows 11 Pro"
    #[arg(long, value_name = "NAME", requires = "hyperv")]
    pub(crate) edition: Option<String>,
    /// How large the disk can become, in GB
    #[arg(long, value_name = "GB", requires = "hyperv", default_value_t = 128, value_parser = clap::value_parser!(u32).range(64..=65_536))]
    pub(crate) disk_gb: u32,
}

/// Making a VM and no image.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct LinuxVm {
    /// Only make a Linux VM with the name --target, for a later --source
    #[arg(
        long,
        requires_all = ["target", "made_of"],
        conflicts_with_all = ["image", "source", "provision_script", "timeout"]
    )]
    pub(crate) linux: bool,
    /// Make that VM from this image. Without IMAGE you choose one from a list
    #[arg(long, value_name = "IMAGE", num_args = 0..=1, requires = "linux", group = "made_of")]
    pub(crate) from: Option<Vec<String>>,
    /// Install that VM in its window, from this installer for arm64
    #[arg(long, value_name = "PATH", requires = "linux", group = "made_of")]
    pub(crate) iso: Option<PathBuf>,
}

/// Making the image that the jobs of one repository get.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct ProjectImage {
    /// Make the Tart image with the toolchains of this repository, before its first job needs it
    #[arg(
        long,
        value_name = "OWNER/NAME",
        conflicts_with_all = [
            "for_containers", "image", "all", "source", "target", "provision_script", "timeout", "linux"
        ]
    )]
    pub(crate) project: Option<String>,
    /// Read the repository's own file at this branch or tag
    #[arg(long = "ref", value_name = "REF", requires = "project")]
    pub(crate) git_ref: Option<String>,
}
