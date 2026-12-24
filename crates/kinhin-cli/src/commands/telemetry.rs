//! `telemetry`. `TelemetryCommand.swift`.

use kinhin_config::ListenAddress;
use kinhin_schema::rpc::TelemetryStatus;
use kinhin_schema::{ReferenceDate, Timestamp};
use serde::Serialize;
use serde_json::Value;

use super::control::refused;
use super::status::timestamp;
use crate::arguments::Format;
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

/// How long a failure counts as one that goes on. Nobody says when it is over.
const RECENT_SECONDS: f64 = 300.0;

/// What `--json` prints.
#[derive(Serialize)]
struct Document<'a> {
    /// Whether one answered. Without one, `status` is what the config would start.
    daemon: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    message: Option<&'a str>,
    status: Value,
}

/// Exits with 0 when telemetry is off or works, and with 1 when something could not be sent lately, or the config turns
/// it on and no daemon runs.
pub(super) async fn run(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    let now = timestamp(machine.clock.wall())?;
    let (status, message) = if client.is_alive().await {
        (client.telemetry_status().await.map_err(refused)?, None)
    } else {
        let status = configured(machine)?;
        let message = if status.enabled {
            "telemetry is enabled in the config, but no daemon is running; it starts with the daemon (kinhin daemon \
             install)"
        } else {
            "no daemon is running; telemetry is off in the config"
        };
        (status, Some(message))
    };
    if format.quiet {
        // The exit code is the answer.
    } else if format.json {
        output.print_json(&Document {
            daemon: message.is_none(),
            message,
            status: with_dates(&status),
        });
    } else {
        output.print(&message.map_or_else(|| lines(&status, now).join("\n"), str::to_owned));
    }
    let needs_attention = status.enabled && (message.is_some() || is_failing(&status, now));
    Ok(if needs_attention { NEEDS_ATTENTION } else { 0 })
}

/// What the config would start. One that is missing or wrong starts nothing.
fn configured(machine: Machine) -> Result<TelemetryStatus, Failure> {
    let (workshop, _) = machine.workshop()?;
    let config = workshop.outline().map(|config| config.telemetry).unwrap_or_default();
    let mut signals: Vec<_> = config.signals.iter().map(|signal| signal.as_str().to_owned()).collect();
    signals.sort_unstable();
    Ok(TelemetryStatus {
        enabled: config.enabled,
        endpoints: std::collections::BTreeMap::new(),
        export_failures: 0,
        job_attributes: Vec::new(),
        last_failure: None,
        last_failure_at: None,
        otlp_protocol: None,
        persist: None,
        prometheus: config.prometheus_listen.map(|it| address(&it)),
        sampling_ratio: None,
        signals,
        started_at: None,
    })
}

fn address(listen: &ListenAddress) -> String {
    let ListenAddress { host, port } = listen;
    if host.contains(':') {
        format!("[{host}]:{port}")
    } else {
        format!("{host}:{port}")
    }
}

/// `status` with dates that a script can read, instead of the numbers of the RPC.
fn with_dates(status: &TelemetryStatus) -> Value {
    let mut document = serde_json::to_value(status).unwrap_or(Value::Null);
    let dates = [
        ("startedAt", status.started_at),
        ("lastFailureAt", status.last_failure_at),
    ];
    for (key, date) in dates.into_iter().filter_map(|(key, date)| Some((key, date?))) {
        document
            .as_object_mut()
            .map(|fields| fields.insert(key.to_owned(), date.timestamp().to_iso8601().into()));
    }
    document
}

fn is_failing(status: &TelemetryStatus, now: Timestamp) -> bool {
    let last = status.last_failure_at.map(ReferenceDate::timestamp);
    last.is_some_and(|last| now.seconds_since(last) < RECENT_SECONDS)
}

fn lines(status: &TelemetryStatus, now: Timestamp) -> Vec<String> {
    if !status.enabled {
        return vec!["telemetry is off (telemetry.enabled is false, or OTEL_SDK_DISABLED is set)".to_owned()];
    }
    let protocol = status.otlp_protocol.as_deref().unwrap_or("?");
    let mut lines = vec![format!(
        "telemetry: on, {protocol}, signals {}",
        status.signals.join(", ")
    )];
    let endpoints = status.endpoints.iter();
    lines.extend(endpoints.map(|(signal, url)| format!("  {signal} -> {url}")));
    let prometheus = status.prometheus.iter();
    lines.extend(prometheus.map(|address| format!("  prometheus: http://{address}/metrics")));
    if !status.job_attributes.is_empty() {
        lines.push(format!("  job dimensions: {}", status.job_attributes.join(", ")));
    }
    let has_traces = status.signals.iter().any(|signal| signal == "traces");
    if let Some(ratio) = status.sampling_ratio.filter(|ratio| has_traces && *ratio < 1.0) {
        // Without the noise of a binary fraction.
        let percent = (ratio * 1e6).round() / 1e4;
        lines.push(format!("  trace sampling: {percent}% of jobs"));
    }
    if status.persist == Some(true) {
        lines.push("  persist: spans and logs are queued on disk".to_owned());
    }
    if let Some(started) = status.started_at {
        lines.push(format!("  running since {}", ago(now, started)));
    }
    lines.push(match status.last_failure_at.zip(status.last_failure.as_ref()) {
        Some((at, problem)) => {
            let kind = if is_failing(status, now) {
                "export problem"
            } else {
                "last export problem"
            };
            format!(
                "  {kind} ({}, {} so far): {problem}",
                ago(now, at),
                status.export_failures
            )
        }
        None => "  no export problems reported".to_owned(),
    });
    lines
}

fn ago(now: Timestamp, then: ReferenceDate) -> String {
    let seconds = now.seconds_since(then.timestamp()).max(0.0);
    if seconds < 90.0 {
        format!("{}s ago", seconds.floor())
    } else if seconds < 5_400.0 {
        format!("{}m ago", (seconds / 60.0).floor())
    } else {
        format!("{}h ago", (seconds / 3_600.0).floor())
    }
}
