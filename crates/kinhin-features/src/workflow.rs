//! `kinhin workflow test`: the jobs of a GitHub Actions workflow file on this machine, before it goes to a forge. Ported from
//! `Sources/KinhinKit/Workflow`, which runs the steps on the machine itself.
//!
//! Here each job gets a Docker container of its own, as closed as that of a `strict` runner, with a copy of the folder. The
//! file can come from anybody: its size and nesting are bounded, and nothing of it is ever a word of a command on this
//! machine. What it says reaches a shell only in the container, where it is meant to run.

mod container;
mod document;
mod error;
mod expression;
mod plan;
mod report;
pub mod route;
mod runner;
mod script;
mod source;
pub(crate) mod yaml;

pub use document::{JobGap, LONGEST_NAME, RunDefaults, RunsOn, WorkflowDocument, WorkflowJob, WorkflowStep};
pub use error::{WorkflowError, WorkflowProblem};
pub use report::{JobReport, Outcome, StepReport, WorkflowReport};
pub use runner::{OnWorkflowEvent, WorkflowEvent, WorkflowTester};
pub use source::{Reader, WorkflowSource, is_workflow, locate};
