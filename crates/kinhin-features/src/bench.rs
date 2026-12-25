//! `kinhin bench`: how fast instances start here, and how fast they do what jobs do. Ported from
//! `Sources/KinhinKit/Benchmarks`.
//!
//! A [`Bench`] runs the suites in instances of its own and writes a report, which [`Reports`] keeps. It pauses the fleet
//! meanwhile and never takes one of its jobs or instances. What it reaches outside itself are the [`Guests`], the
//! [`SharedFleet`], and the commands and the clock that every other feature has too.

mod boot;
mod context;
mod error;
mod hold;
mod host;
mod machine;
mod options;
mod place;
mod plan;
mod progress;
mod runner;
#[cfg(test)]
mod samples;
mod scripts;
mod store;
#[cfg(test)]
mod tests;
mod text;
mod toolchain_plan;
mod toolchains;
mod video;
mod workflow;
mod workloads;
mod xcode;

pub use error::BenchError;
pub use machine::{Bench, FleetLoad, Guests, SharedFleet};
pub use options::{MOST_ITERATIONS, default_options, default_suites, validate};
pub use progress::Progress;
pub use store::Reports;
pub use text::{duration, has_failures, progress_line, summary, throughput};
use tokio::task::spawn_blocking;

/// The name of the benchmark in the log.
const COMPONENT: &str = "bench";

/// Does `work` with files off the async threads. `None` only when the process ends.
async fn on_disk<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static) -> Option<T> {
    spawn_blocking(work).await.ok()
}
