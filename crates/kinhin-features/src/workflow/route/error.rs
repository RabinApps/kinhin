//! Why a workflow cannot be routed. `WorkflowRouteCLIError` and `WorkflowRouteEditor.EditError`.

use super::super::WorkflowError;

/// Why nothing in a workflow was changed.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum RouteError {
    /// There is no file at this path.
    #[error("no workflow file at {0}")]
    NoFile(String),
    /// This folder is no repository with workflows.
    #[error("no .github/workflows/ in {0} — run from a repo checkout")]
    NoFolder(String),
    /// No workflow has the first name in the second folder.
    #[error("no workflow named '{0}' in {1}")]
    NoneNamed(String, String),
    /// Several have the name: these files.
    #[error("more than one workflow named '{0}': {files} — pass a file path instead", files = .1.join(", "))]
    SeveralNamed(String, Vec<String>),
    /// There is no job with the first name, but these.
    #[error("no job named '{0}'; known jobs: {jobs}", jobs = .1.join(", "))]
    UnknownJob(String, Vec<String>),
    /// The file at this path is somewhere else.
    #[error("cannot edit {0}: a symbolic link there leads outside the repository")]
    Outside(String),
    /// The file is no workflow.
    #[error(transparent)]
    Invalid(#[from] WorkflowError),
    /// The change would also change something else in this file.
    #[error(
        "cannot edit {0}: its jobs share parts, so that more than the runs-on: of these jobs would change. Edit it by hand"
    )]
    Entangled(String),
    /// This file is not as it was when it was read.
    #[error("{0} was changed meanwhile, so nothing was written: run the command again")]
    Changed(String),
    /// This file cannot be written, and why.
    #[error("cannot write {0}: {1}")]
    NotWritten(String, String),
}

impl RouteError {
    /// Whether another command line is the way out.
    #[must_use]
    pub const fn is_usage(&self) -> bool {
        !matches!(self, Self::Invalid(_) | Self::Changed(_) | Self::NotWritten(..))
    }
}
