//! Sends what kinhin measures about itself to other programs: `telemetry:` in the config. Ported from
//! `Sources/KinhinKit/Telemetry`; what is measured is in [`kinhin_core::telemetry`].
//!
//! | Module | What it does |
//! |---|---|
//! | `settings` | What to send where, from the config and the `OTEL_*` variables |
//! | `metrics` | Adds up what was measured |
//! | `pipeline` | Keeps what was recorded until it is sent, again and again |
//! | `otlp` | The messages of the OpenTelemetry protocol, and the bytes they are made of |
//! | `sender` | Sends one, over HTTP or gRPC |
//! | `outbox` | The messages that a collector has not taken yet, in memory or on disk |
//! | `prometheus` | The metrics as Prometheus reads them, and where it fetches them |
//! | `health` | What could not be sent |
//! | `service` | Starts and ends all this |
//!
//! Swift leaves most of it to the OpenTelemetry SDK. The one for Rust runs threads of its own, writes its problems to a
//! global log and cannot serve Prometheus, so the few messages that are needed are written here.
//!
//! Nothing of the engine waits for any of it: recording only takes a lock for a moment, and what no longer fits is left
//! out.

mod health;
mod metrics;
mod otlp;
mod outbox;
mod pipeline;
mod prometheus;
mod sender;
mod service;
mod settings;

pub use service::{Outcome, Service, Surroundings};
pub use settings::{Sampler, Settings};

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::SystemTime;

/// Why telemetry cannot start.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The system's certificates or proxy settings cannot be read, or the certificates of `ca_file` cannot be used.
    #[error("the connection to the collector could not be set up: {0}")]
    Setup(#[source] reqwest::Error),
    /// The file with the certificates to trust cannot be read.
    #[error("the collector CA file is unusable: cannot read '{}': {source}", path.display())]
    CaFile {
        /// The file.
        path: PathBuf,
        /// Why.
        source: kinhin_core::Error,
    },
    /// It holds none.
    #[error("the collector CA file is unusable: '{}' contains no PEM certificate", .0.display())]
    NoCertificates(PathBuf),
    /// The address for Prometheus cannot be used.
    #[error("could not start the Prometheus endpoint: {0}")]
    Listen(#[source] std::io::Error),
    /// The folder for `persist` cannot be used.
    #[error("telemetry.persist: cannot use the queue directory {}: {source}", path.display())]
    Queue {
        /// The folder.
        path: PathBuf,
        /// Why.
        source: kinhin_core::Error,
    },
    /// Reading all this broke down.
    #[error("telemetry could not be set up: {0}")]
    Broken(#[from] tokio::task::JoinError),
}

/// What telemetry does. `TelemetryStatus`.
#[derive(Clone, Debug, PartialEq)]
pub struct Status {
    /// The names of the signals that are sent, sorted.
    pub signals: Vec<&'static str>,
    /// How.
    pub protocol: &'static str,
    /// Where each goes, without anything in the address that may be secret.
    pub endpoints: BTreeMap<&'static str, String>,
    /// Where Prometheus finds the metrics.
    pub prometheus: Option<String>,
    /// What the metrics of a job say about it.
    pub job_attributes: Vec<&'static str>,
    /// Since when.
    pub started_at: SystemTime,
    /// The share of the traces that is recorded.
    pub sampling_ratio: f64,
    /// Whether what a collector does not take is kept on disk.
    pub persist: bool,
    /// How often something could not be sent.
    pub failures: u64,
    /// When that was the last time, and why.
    pub last_failure: Option<(SystemTime, String)>,
}
