//! What happens when a config asks for isolation on the machine itself. `HostSandboxMode.swift`.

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
    /// What a sandbox denies and jobs often need. That is its policy; nobody has looked at the jobs.
    pub const WOULD_BLOCK: [&'static str; 5] = [
        "installing git hooks, and writing .gitconfig or shell startup files in the job's work directory",
        "reading ~/.ssh and the login Keychain, so no code signing with an identity stored there",
        "the iOS Simulator",
        "writes outside the job's own directory",
        "network access to hosts that are not on an allow-list",
    ];

    /// What the user should know about runners that start without isolation.
    #[must_use]
    pub fn warning(&self) -> Option<String> {
        match self {
            Self::Warn(routes) => Some(format!(
                "host routes {} run unisolated for now; the sandbox becomes the default in a later release and would \
                 block: {}. Set isolation: none on the route to keep running unisolated",
                routes.join(", "),
                Self::WOULD_BLOCK.join("; ")
            )),
            Self::Unisolated | Self::Refuse(_) => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_routes_that_ask_for_nothing_are_warned_about() {
        let warning = HostSandboxMode::Warn(vec!["acme/web".to_owned(), "acme/api@Deploy".to_owned()]).warning();
        let warning = warning.unwrap();
        assert!(
            warning.starts_with("host routes acme/web, acme/api@Deploy run unisolated for now"),
            "{warning}"
        );
        assert!(warning.contains("; the iOS Simulator; "), "{warning}");
        assert_eq!(HostSandboxMode::Unisolated.warning(), None);
        assert_eq!(
            HostSandboxMode::Refuse("host route acme/web".to_owned()).warning(),
            None
        );
    }
}
