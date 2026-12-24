//! How long the queue will take to clear, from how long finished jobs took.
//!
//! Ported from `FleetEngine+ETA.swift`, `FleetEngine+ETAEstimates.swift` and `ETAConfidence.swift` at `3373f2c8` (pull
//! request 284). The caller reads the history and the fleet's status, and passes both in with the time.

mod confidence;
mod means;
mod queue;

pub use confidence::Confidence;
pub use means::{JobMeans, StepMeans, StepSample};
pub use queue::{Estimate, Fleet, History, QueuedEstimate, QueuedJob, RunningEstimate, RunningJob, estimate};

use kinhin_domain::{RuntimeId, Timestamp};

/// One finished job that counts towards an estimate: it did not fail, and took longer than no time at all.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct JobSample {
    /// How long it ran.
    pub seconds: f64,
    /// Where it ran. `None` for a job from a forge's history, which does not say, and for a runtime this build does not
    /// know.
    pub runtime: Option<RuntimeId>,
    /// When it was recorded.
    pub captured_at: Timestamp,
}
