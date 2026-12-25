//! Why there is no benchmark. `BenchmarkError.swift`.

use kinhin_domain::{CategorizedError, ErrorCategory, RuntimeError, RuntimeId};

/// Why a benchmark did not start, or did not get to its end. The texts are Swift's: clients look for some of them.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum BenchError {
    /// Something was asked for that cannot be run.
    #[error("invalid benchmark option: {0}")]
    Invalid(String),
    /// The fleet has instances, and nobody agreed to pause it.
    #[error(
        "the fleet has {active} live VM(s) ({busy} busy); a benchmark pauses it while it runs. Confirm with --yes (the \
         CLI) or the app's dialog."
    )]
    FleetBusy {
        /// How many instances there are.
        active: usize,
        /// How many of them have a job.
        busy: usize,
    },
    /// The jobs of the fleet did not end in time.
    #[error("{0} busy VM(s) did not finish in time; re-run with --force to benchmark anyway")]
    DrainTimeout(usize),
    /// The fleet does not say what it does, or cannot be paused.
    #[error("the fleet could not be paused for the benchmark: {0}")]
    Fleet(String),
    /// A runtime that was asked for does not work here.
    #[error("the {name} runtime is not ready: {why}", name = .runtime.as_str())]
    RuntimeUnavailable {
        /// The runtime.
        runtime: RuntimeId,
        /// Why.
        why: String,
    },
    /// Its image is not there.
    #[error("image '{image}' is not on this {noun} for {name}; run `kinhin image prepare` first", name = .runtime.as_str())]
    ImageMissing {
        /// The runtime.
        runtime: RuntimeId,
        /// The image.
        image: String,
        /// What this machine is called.
        noun: &'static str,
    },
    /// The disk is too full.
    #[error("a benchmark needs about {needed} GB free disk, but only {free} GB is free")]
    InsufficientDisk {
        /// How much is needed, in GB.
        needed: i64,
        /// How much there is, in GB.
        free: i64,
    },
    /// Nothing of what was asked for can run.
    #[error("nothing to benchmark: {0}")]
    NothingToRun(String),
    /// One at a time: two would measure each other.
    #[error("a benchmark is already running ({0})")]
    AlreadyRunning(String),
    /// There is no run or report with this id.
    #[error("no benchmark run '{0}'")]
    UnknownRun(String),
    /// Something that a suite needs did not work.
    #[error("benchmark step '{step}' failed: {detail}")]
    StepFailed {
        /// What was done.
        step: String,
        /// Why it failed.
        detail: String,
    },
    /// The runtime's own error.
    #[error("{0}")]
    Runtime(String),
    /// The files of the run cannot be written.
    #[error("the benchmark cannot write {what}: {why}")]
    Disk {
        /// What was to be written.
        what: &'static str,
        /// Why it was not.
        why: String,
    },
    /// Somebody cancelled it.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for BenchError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

impl From<RuntimeError> for BenchError {
    fn from(error: RuntimeError) -> Self {
        match error {
            RuntimeError::Cancelled => Self::Cancelled,
            error => Self::Runtime(error.to_string()),
        }
    }
}

impl BenchError {
    pub(super) fn step(step: impl Into<String>, detail: impl Into<String>) -> Self {
        Self::StepFailed {
            step: step.into(),
            detail: detail.into(),
        }
    }
}
