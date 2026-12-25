//! Tasks, doctor, telemetry, alerting and the other features. So far: the models that healing can ask,
//! the webhooks that hear about problems, telemetry, tasks and their sandbox, the test of a workflow file, videos, and
//! benchmarks.
#![forbid(unsafe_code)]

mod address;
pub mod alerts;
pub mod bench;
pub mod healing;
pub mod sandbox;
pub mod tasks;
pub mod telemetry;
pub mod video;
pub mod workflow;
