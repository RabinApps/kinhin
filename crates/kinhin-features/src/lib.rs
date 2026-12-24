//! Tasks, doctor, telemetry, alerting and the other features. So far: the models that healing can ask,
//! the webhooks that hear about problems, telemetry, and tasks.
#![forbid(unsafe_code)]

mod address;
pub mod alerts;
pub mod healing;
pub mod tasks;
pub mod telemetry;
