//! Text of the runner and toolchain scripts.
//!
//! [`registration_script`] builds what turns a guest into a forge's runners; [`gitea_runner_install_script`] and
//! [`container`] build what goes into a Linux container image, and what runs before a registration. The text is the one
//! the Swift engine sends, byte for byte: the files in `src/scripts/`, with the values filled in.
//!
//! The machine itself takes no script: [`host_registration`] gives the programs to run there, and [`gitea_runner_asset`]
//! names the one to install first.
//!
//! Ported so far: Gitea and Forgejo in Linux containers and on the machine itself. Everything else is a
//! [`BootstrapError::NotPorted`].
//!
//! Nothing here runs a script or reads anything from outside.
#![forbid(unsafe_code)]

pub mod container;
mod error;
mod gitea;
mod host;
mod quote;
mod registration;
mod runner_user;
mod template;
mod version;

pub use error::BootstrapError;
pub use gitea::{
    GITEA_RUNNER_RELEASES, gitea_runner_asset, gitea_runner_install_script, gitea_runner_platform, published_digest,
};
pub use host::{HOST_JOB_LOGS, HOST_MARKER, HostFile, HostRegistration, HostRunner, host_registration};
pub use quote::shell_word;
pub use registration::registration_script;
pub use version::RunnerVersion;
