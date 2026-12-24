//! What happens when a config asks for isolation on the machine itself. `HostSandboxMode.swift`.

use crate::HostOs;

/// How the host runtime treats its runners. One value covers all of them: they share labels, so any of them can get any
/// job of a host route.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum HostSandboxMode {
    /// Every host route says `isolation: none`, so jobs run without isolation, as chosen.
    Unisolated,
    /// These routes ask for nothing. For now their jobs run without isolation, and a warning says what a sandbox would
    /// block.
    Warn(Vec<String>),
    /// This asks for isolation, such as `host route acme/api`. A runner agent cannot run in a sandbox yet, so none is
    /// started.
    Refuse(String),
}

impl HostSandboxMode {
    /// What a sandbox on `os` denies and jobs often need. That is its policy; nobody has looked at the jobs.
    #[must_use]
    pub const fn would_block(os: HostOs) -> &'static [&'static str] {
        match os {
            HostOs::MacOs => &[
                GIT_HOOKS,
                "reading ~/.ssh and the login Keychain, so no code signing with an identity stored there",
                "the iOS Simulator",
                WRITES,
                NETWORK,
            ],
            HostOs::Linux | HostOs::Windows => &[
                GIT_HOOKS,
                "reading ~/.ssh and other credentials of the user",
                "using Docker",
                WRITES,
                NETWORK,
            ],
        }
    }

    /// What the user should know about runners that start without isolation on `os`.
    #[must_use]
    pub fn warning(&self, os: HostOs) -> Option<String> {
        match self {
            Self::Warn(routes) => {
                let rights = os.host_job_rights();
                let rights = rights.map(|rights| format!(". {rights}")).unwrap_or_default();
                Some(format!(
                    "host routes {} run unisolated for now; the sandbox becomes the default in a later release and \
                     would block: {}. Set isolation: none on the route to keep running unisolated{rights}",
                    routes.join(", "),
                    Self::would_block(os).join("; ")
                ))
            }
            Self::Unisolated | Self::Refuse(_) => None,
        }
    }
}

const GIT_HOOKS: &str =
    "installing git hooks, and writing .gitconfig or shell startup files in the job's work directory";
const WRITES: &str = "writes outside the job's own directory";
const NETWORK: &str = "network access to hosts that are not on an allow-list";

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_routes_that_ask_for_nothing_are_warned_about() {
        let mode = HostSandboxMode::Warn(vec!["acme/web".to_owned(), "acme/api@Deploy".to_owned()]);
        let warning = mode.warning(HostOs::MacOs).unwrap();
        assert!(
            warning.starts_with("host routes acme/web, acme/api@Deploy run unisolated for now"),
            "{warning}"
        );
        assert!(warning.contains("; the iOS Simulator; "), "{warning}");
        assert!(warning.ends_with("to keep running unisolated"), "{warning}");
        for os in [HostOs::Linux, HostOs::Windows] {
            let warning = mode.warning(os).unwrap();
            assert!(warning.contains("; using Docker; "), "{warning}");
            assert!(!warning.contains("Keychain"), "{warning}");
            assert!(warning.contains("it can read all files of that user"), "{warning}");
        }
        assert_eq!(HostSandboxMode::Unisolated.warning(HostOs::Linux), None);
        assert_eq!(
            HostSandboxMode::Refuse("host route acme/web".to_owned()).warning(HostOs::Linux),
            None
        );
    }
}
