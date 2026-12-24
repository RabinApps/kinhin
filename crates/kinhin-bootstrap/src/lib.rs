//! Text of the runner and toolchain scripts.
//!
//! [`registration_script`] builds what turns a guest into a forge's runners; [`gitea_runner_install_script`] and
//! [`container`] build what goes into a Linux container image, and what runs before a registration. The text is the one
//! the Swift engine sends, byte for byte: the files in `src/scripts/`, with the values filled in.
//!
//! Ported so far: Gitea and Forgejo in Linux containers. Everything else is a [`BootstrapError::NotPorted`].
//!
//! Nothing here runs a script or reads anything from outside.
#![forbid(unsafe_code)]

pub mod container;
mod error;
mod gitea;
mod quote;
mod registration;
mod runner_user;
mod template;
mod version;

pub use error::BootstrapError;
pub use gitea::gitea_runner_install_script;
pub use quote::shell_word;
pub use registration::registration_script;
pub use version::RunnerVersion;
