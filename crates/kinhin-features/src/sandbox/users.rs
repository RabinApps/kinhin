//! The separate users of a Mac that `isolation: strict` tasks run as. Ported from `Sources/KinhinKit/Sandbox/SandboxUser`.
//!
//! `sudo kinhin sandbox setup` makes a pool of hidden users, a list of all it made, and a rule for `sudo`. The rule lets the
//! user who installed it start a copy of kinhin that only root can change, with a few fixed command lines: make a user for one
//! run, run a shell as that user, and remove them. All places and formats are those of Swift, so either can go on with what the
//! other installed.
//!
//! What runs as root takes nothing from its caller but the number of a slot. It checks every folder on the way to a file and
//! follows no link: see [`RootFiles`](super::root_files::RootFiles).

mod ephemeral;
mod installer;
mod layout;
mod machine;
mod provisioner;
mod script;
mod status;
mod step;
mod sudoers;
mod tools;

pub(crate) use ephemeral::PerTaskUser;
pub use ephemeral::{Ephemeral, EphemeralCommand, EphemeralEnd};
pub use installer::{InstallOptions, Installer};
pub use layout::{INSTALL_USERS, USERS_ROOT};
pub use machine::UsersMachine;
pub(crate) use provisioner::Provisioner;
pub(crate) use script::UserRun;
pub use status::{PoolUser, SandboxUsers, UsersStatus};
