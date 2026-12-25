//! What is wrong with a workflow file, and why a test of one has no result. `WorkflowError.swift`.

use std::path::Path;

use kinhin_domain::{CategorizedError, ErrorCategory};

/// Why a workflow cannot be tested.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum WorkflowError {
    /// Its file cannot be read. The name of the file, and why.
    #[error("could not read {0}: {1}")]
    Unreadable(String, String),
    /// Its file is no YAML. The name of the file, and why.
    #[error("invalid YAML in {0}: {1}")]
    InvalidYaml(String, String),
    /// Its file has no jobs.
    #[error("{0} defines no jobs")]
    NoJobs(String),
    /// Nobody can follow that many jobs. The name of the file, and how many there may be.
    #[error("{0} defines more than {1} jobs")]
    TooManyJobs(String, usize),
    /// The folder has none.
    #[error("no workflow found in {0}")]
    NoneFound(String),
    /// The folder has several, with these names.
    #[error("more than one workflow found: {} — pass a file path", .0.join(", "))]
    Ambiguous(Vec<String>),
    /// There is no job with the first name, but these.
    #[error("no job named or keyed '{0}'; jobs: {jobs}", jobs = .1.join(", "))]
    UnknownJob(String, Vec<String>),
    /// These jobs need each other.
    #[error("circular or invalid `needs:` dependency: {}", .0.join(" → "))]
    CyclicNeeds(Vec<String>),
    /// A step asks for a shell that is not supported.
    #[error("unsupported shell '{0}'; only bash, sh and zsh are supported")]
    UnsupportedShell(String),
    /// The path does not say where the file is, whatever folder somebody is in.
    #[error("'{0}' is not a full path")]
    RelativePath(String),
    /// Somebody else owns the file or its folder.
    #[error("{0} belongs to another user, so this daemon does not run it")]
    OfAnotherUser(String),
    /// The folder that every job gets a copy of holds far more than a project.
    #[error(
        "every job gets a copy of the folder of its project, and for this file that is {0}, with all your files in it: put \
         the workflow into the folder of a project"
    )]
    FolderTooWide(String),
    /// The folder cannot be copied.
    #[error("the folder {0} cannot be copied into a container: {1}")]
    FolderNotCopied(String, String),
}

impl CategorizedError for WorkflowError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Config
    }
}

/// Why a test has no result.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum WorkflowProblem {
    /// Something is wrong with the workflow.
    #[error(transparent)]
    Invalid(#[from] WorkflowError),
    /// There is no container for a job, or none that is as closed as it has to be.
    #[error("no container for the job '{job}': {why}")]
    NoContainer {
        /// The id of the job.
        job: String,
        /// Why.
        why: String,
    },
    /// Somebody cancelled it. Its containers are gone.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for WorkflowProblem {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Invalid(error) => error.category(),
            Self::NoContainer { .. } | Self::Cancelled => ErrorCategory::Runtime,
        }
    }
}

/// What messages call the file at `path`.
pub(super) fn name_of(path: &Path) -> String {
    path.file_name()
        .unwrap_or(path.as_os_str())
        .to_string_lossy()
        .into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_problem_has_its_kind_and_swifts_words() {
        let list = |names: [&str; 2]| names.map(str::to_owned).to_vec();
        for (error, text) in [
            (
                WorkflowError::Ambiguous(list(["a.yml", "b.yml"])),
                "more than one workflow found: a.yml, b.yml — pass a file path",
            ),
            (
                WorkflowError::UnknownJob("x".to_owned(), list(["a", "b"])),
                "no job named or keyed 'x'; jobs: a, b",
            ),
            (
                WorkflowError::CyclicNeeds(list(["a", "b"])),
                "circular or invalid `needs:` dependency: a → b",
            ),
        ] {
            assert_eq!(
                (error.to_string().as_str(), error.category()),
                (text, ErrorCategory::Config)
            );
            assert_eq!(WorkflowProblem::from(error).category(), ErrorCategory::Config);
        }
        assert_eq!(WorkflowProblem::Cancelled.category(), ErrorCategory::Runtime);
    }
}
