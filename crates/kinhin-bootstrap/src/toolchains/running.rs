//! Installing toolchains in a guest that already has runners. `ToolchainAdd.installScript`.

use kinhin_domain::ToolchainsConfig;

use super::ToolchainsInstall;
use super::mac::{self, Selection as MacSelection};
use super::selection::Selection;
use crate::runner_user::{PRELUDE, RunnerUser};
use crate::template::render;

const RUNNER_USER: &str = include_str!("../scripts/toolchains/runner-user.sh");
const FOR_USER: &str = include_str!("../scripts/toolchains/for-user.sh");

/// The most runners that one guest can hold. One may have more of them than the config asks for now, so every one is
/// looked for.
const MOST_RUNNERS: usize = 8;

/// What the instance is, which decides how its own user installs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RunningGuest {
    /// A container, whose user is root.
    Container,
    /// A VM with Linux, whose user may use `sudo`.
    LinuxVm,
    /// A VM with macOS.
    MacVm,
}

/// Installs `toolchains` as the guest's own user, and then for each runner user what every user has of its own: the tools
/// of mise, the packages of npm and, on macOS, the gems.
#[must_use]
pub fn running_install_script(guest: RunningGuest, toolchains: &ToolchainsConfig) -> String {
    let (owner, own) = match guest {
        RunningGuest::Container => (ToolchainsInstall::new(toolchains), linux_user(toolchains)),
        RunningGuest::LinuxVm => (ToolchainsInstall::in_vm(toolchains), linux_user(toolchains)),
        RunningGuest::MacVm => {
            let own = MacSelection::new(toolchains).for_runner_user();
            (ToolchainsInstall::in_mac(toolchains), own)
        }
    };
    let own = (!own.is_empty()).then(|| mac::install(&own));
    let user = |index| {
        let user = RunnerUser::new(index);
        let mut steps = user.copy_toolchains_script();
        if let Some(own) = &own {
            steps.push('\n');
            steps.push_str(&render(FOR_USER, &[("user", user.name()), ("install", own)]));
        }
        render(RUNNER_USER, &[("user", user.name()), ("steps", &steps)])
    };
    let parts = [owner.script, PRELUDE.to_owned()].into_iter();
    let parts: Vec<String> = parts.chain((1..=MOST_RUNNERS).map(user)).collect();
    // The shell reads the script from its standard input: it has to have all of it before an installer can take some.
    format!("{{\n{}\n}} </dev/null\n", parts.join("\n\n"))
}

/// Gems are for the whole system on Linux.
fn linux_user(toolchains: &ToolchainsConfig) -> MacSelection {
    let Selection { mise, npm, .. } = Selection::new(toolchains);
    MacSelection::of_user(mise, npm)
}
