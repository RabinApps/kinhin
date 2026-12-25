//! Installing toolchains in an image, of Linux or of macOS: the catalog, the script for a `toolchains:` section, and the
//! `kinhin-toolchain` command that every image has for the steps of a job. Ported from `ToolchainCatalog`,
//! `ReleaseInstaller`, `RunnerBootstrap+Toolchains` and the Linux half of `RunnerBootstrap+ToolchainHelper`.
//!
//! The scripts are Swift's, but for one thing: a tool that does not run fails the script. Swift joins the checks with
//! `&&` and goes on after them, and `set -e` only counts the last command of such a list.

mod catalog;
mod helper;
mod installation;
mod mac;
mod running;
mod script;
mod selection;
mod vm_cache;

pub use helper::{helper_install_script, toolchain_helper};
pub use installation::{Installation, installation};
pub use running::{RunningGuest, running_install_script};
pub use vm_cache::{VM_CACHE_SHARE, vm_cache_prefix};

use kinhin_domain::ToolchainsConfig;

use catalog::{STACKS, TOOLS};
use script::Privilege;
use selection::Selection;

/// How to install a set of toolchains.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ToolchainsInstall {
    /// Installs and then runs each of them. It fails when one does not run.
    pub script: String,
    /// The entries that only exist on macOS, which are left out.
    pub skipped: Vec<String>,
    /// Whether an entry means what is newest, so that the same script can install something else tomorrow.
    pub is_unpinned: bool,
}

/// What the tool or stack `id` of the catalog is, for people.
#[must_use]
pub fn toolchain_summary(id: &str) -> Option<&'static str> {
    let tool = TOOLS.iter().find(|tool| tool.id == id).map(|tool| tool.summary);
    tool.or_else(|| STACKS.iter().find(|stack| stack.id == id).map(|stack| stack.summary))
}

impl ToolchainsInstall {
    /// How to install `toolchains`, whose entries were checked when the config was loaded.
    #[must_use]
    pub fn new(toolchains: &ToolchainsConfig) -> Self {
        Self::by(Privilege::Root, toolchains)
    }

    /// The same for a Linux VM, whose user is an ordinary one that may use `sudo`. What belongs to a user, such as the
    /// tools of mise, is that user's, who also runs the jobs.
    #[must_use]
    pub fn in_vm(toolchains: &ToolchainsConfig) -> Self {
        Self::by(Privilege::Job, toolchains)
    }

    /// The same for a VM with macOS, with Homebrew and mise, which its base image must have. Nothing is skipped: whatever
    /// the catalog does not know is a formula of Homebrew or a tool of mise.
    #[must_use]
    pub fn in_mac(toolchains: &ToolchainsConfig) -> Self {
        Self {
            script: mac::install(&mac::Selection::new(toolchains)),
            skipped: Vec::new(),
            is_unpinned: selection::is_unpinned(toolchains),
        }
    }

    fn by(privilege: Privilege, toolchains: &ToolchainsConfig) -> Self {
        let selection = Selection::new(toolchains);
        Self {
            script: script::install(&selection, privilege),
            skipped: selection.skipped,
            is_unpinned: selection::is_unpinned(toolchains),
        }
    }
}

#[cfg(test)]
mod tests;

#[cfg(test)]
mod mac_tests;

#[cfg(test)]
mod running_tests;
