//! What a registration script is built from.

use std::collections::BTreeMap;

use crate::{Forge, InstanceId, RepoRoute, Secret};

/// Where a registration script runs. The same forge registers differently in each: paths, the runtime marker some agents
/// need, and who owns the work directory.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RegistrationGuest {
    /// A Tart VM. The guest may be macOS or Linux, so paths use `$HOME/...`.
    TartVm,
    /// An Apple container or Docker container (`/opt/<agent>` layout, root).
    LinuxContainer,
    /// A Windows container in Docker (`C:\\<agent>` layout, administrator). Its scripts are for `PowerShell`.
    WindowsContainer,
    /// A Windows VM of Hyper-V. As in a container, but the session that the script runs in ends with it.
    HyperVVm,
    /// The host itself.
    Host,
}

impl RegistrationGuest {
    /// Where the baked agent that `runner_sandbox` copies per runner lives in this guest (a shell word); `None` for the
    /// host and guests with Windows, which the setting does not cover.
    #[must_use]
    pub const fn sandbox_template<'a>(self, vm: &'a str, container: &'a str) -> Option<&'a str> {
        match self {
            Self::TartVm => Some(vm),
            Self::LinuxContainer => Some(container),
            Self::WindowsContainer | Self::HyperVVm | Self::Host => None,
        }
    }
}

/// Everything a registration script is built from.
#[derive(Clone, Copy)]
pub struct RegistrationRequest<'a> {
    /// The forge the runners register with.
    pub forge: &'a dyn Forge,
    /// The shared registration token.
    pub token: &'a Secret<String>,
    /// Per-runner credentials, keyed by runner name. With a one-job credential in `token`
    /// ([`JobAcquisitionForge`](crate::JobAcquisitionForge)), the job each runner is to take.
    pub runner_tokens: &'a BTreeMap<String, Secret<String>>,
    /// The instance.
    pub instance: &'a InstanceId,
    /// How many runners to register.
    pub runner_count: usize,
    /// The route the instance was built for.
    pub route: &'a RepoRoute,
    /// The pool's labels, when it overrides the forge's own.
    pub labels: Option<&'a [String]>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sandbox_template_depends_on_the_guest() {
        let template = |guest: RegistrationGuest| guest.sandbox_template("vm", "container");
        assert_eq!(template(RegistrationGuest::TartVm), Some("vm"));
        assert_eq!(template(RegistrationGuest::LinuxContainer), Some("container"));
        assert_eq!(template(RegistrationGuest::WindowsContainer), None);
        assert_eq!(template(RegistrationGuest::HyperVVm), None);
        assert_eq!(template(RegistrationGuest::Host), None);
    }
}
