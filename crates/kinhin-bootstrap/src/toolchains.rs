//! Installing toolchains in a Linux container image: the catalog, the script for a `toolchains:` section, and the
//! `kinhin-toolchain` command that every image has for the steps of a job. Ported from `ToolchainCatalog`,
//! `ReleaseInstaller` and the Linux halves of `RunnerBootstrap+Toolchains` and `RunnerBootstrap+ToolchainHelper`.
//!
//! The scripts are Swift's, but for one thing: a tool that does not run fails the script. Swift joins the checks with
//! `&&` and goes on after them, and `set -e` only counts the last command of such a list.

mod catalog;
mod helper;
mod script;
mod selection;

pub use helper::helper_install_script;

use kinhin_domain::ToolchainsConfig;

use script::Privilege;
use selection::Selection;

/// How to install a set of toolchains.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ToolchainsInstall {
    /// Installs and then runs each of them, as root. It fails when one does not run.
    pub script: String,
    /// The entries that only exist on macOS, which are left out.
    pub skipped: Vec<String>,
}

impl ToolchainsInstall {
    /// How to install `toolchains`, whose entries were checked when the config was loaded.
    #[must_use]
    pub fn new(toolchains: &ToolchainsConfig) -> Self {
        let selection = Selection::new(toolchains);
        Self {
            script: script::install(&selection, Privilege::Root),
            skipped: selection.skipped,
        }
    }
}

#[cfg(test)]
mod tests;
