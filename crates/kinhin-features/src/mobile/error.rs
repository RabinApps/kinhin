//! Why a mobile project cannot be set up. `MobileScaffoldError`.

/// Why nothing, or not all, was set up.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum MobileError {
    /// There is no folder at this path.
    #[error("no such directory: {0}")]
    NoFolder(String),
    /// The folder at this path is no project of an app.
    #[error("no iOS or Android project in {0}; pass --framework")]
    NoProject(String),
    /// The folder has no project of either system, though one of this framework has. The folder, and the framework.
    #[error("no ios/ or android/ folder in {0} for a {1} project")]
    NoPlatform(String, &'static str),
    /// The path of the app in its repository cannot be in a pipeline.
    #[error(
        "the pipeline has to name the project folder, and {0:?} holds characters a CI system or its shell would read as \
         something else; rename it to letters, digits and . _ - + @"
    )]
    UnsafePath(String),
    /// The Gemfile at this path is there but not readable.
    #[error("{0} exists but cannot be read")]
    UnreadableGemfile(String),
    /// A file cannot be written. Its path, and why.
    #[error("cannot write {0}: {1}")]
    NotWritten(String, String),
}

impl MobileError {
    /// Whether another command line, or another folder, is the way out.
    #[must_use]
    pub const fn is_usage(&self) -> bool {
        match self {
            Self::NoFolder(_) | Self::NoProject(_) | Self::NoPlatform(..) | Self::UnsafePath(_) => true,
            Self::UnreadableGemfile(_) | Self::NotWritten(..) => false,
        }
    }
}
