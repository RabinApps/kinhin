//! Tasks, doctor, telemetry, alerting and the other features. So far: the models that healing can ask,
//! and the webhooks that hear about problems.
#![forbid(unsafe_code)]

mod address;
pub mod alerts;
pub mod healing;
