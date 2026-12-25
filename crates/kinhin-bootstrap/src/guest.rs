//! Where the image of a guest has the runner agents.

/// A guest that a script registers runners in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Guest {
    /// A Linux container, whose user is root and which has the agents in `/opt`.
    Container,
    /// A Tart VM with macOS or Linux, whose user is an ordinary one that has the agents at home.
    Vm,
}

impl Guest {
    /// The file or directory `name` of the agents, as it stands between double quotes.
    pub(crate) fn between_quotes(self, name: &str) -> String {
        match self {
            Self::Container => format!("/opt/{name}"),
            Self::Vm => format!("$HOME/{name}"),
        }
    }

    /// The same as a word of its own.
    pub(crate) fn word(self, name: &str) -> String {
        match self {
            Self::Container => format!("/opt/{name}"),
            Self::Vm => format!("\"$HOME/{name}\""),
        }
    }

    /// The same as a path for [`path_word`](crate::quote::path_word).
    pub(crate) fn path(self, name: &str) -> String {
        match self {
            Self::Container => format!("/opt/{name}"),
            Self::Vm => format!("~/{name}"),
        }
    }
}
