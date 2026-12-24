//! `eta`. `EtaCommand.swift` of the pull request that adds it to Swift (docs/plans/rust-flutter/rust-core.md, "Queue
//! ETA").

use kinhin_schema::rpc::{EtaConfidence, EtaStatus, QueueClearEta};
use serde::Serialize;

use super::control::refused;
use crate::arguments::{EtaChange, EtaCommand, Format};
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

const NO_DAEMON: &str = "no daemon running; kinhin eta works while a daemon is active";

/// What `eta status --json` prints. `ETAStatusPayload`
#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct StatusDocument<'a> {
    enabled: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    lookback_days: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    min_samples: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    queue_clear: Option<QueueClearEta>,
    #[serde(skip_serializing_if = "Option::is_none")]
    samples: Option<i64>,
    store_built: bool,
}

/// What `eta clear --json` and `eta rebuild --json` print. `ETAActionPayload`
#[derive(Serialize)]
struct ChangeDocument<'a> {
    action: &'a str,
    message: &'a str,
    result: &'a str,
}

/// `format` is from in front of `command`.
pub(super) async fn run(
    machine: &Machine,
    format: Format,
    command: Option<EtaCommand>,
    output: &mut Output,
) -> Result<u8, Failure> {
    match command {
        None => status(machine, format, output).await,
        Some(EtaCommand::Status(own)) => status(machine, format.or(own), output).await,
        Some(EtaCommand::Clear(change)) => clear(machine, with(change, format), output).await,
        Some(EtaCommand::Rebuild(change)) => rebuild(machine, with(change, format), output).await,
    }
}

const fn with(change: EtaChange, format: Format) -> EtaChange {
    EtaChange {
        format: change.format.or(format),
        ..change
    }
}

/// Exits with 0 when a daemon answered, whether it estimates or not, and with 1 when there is none.
async fn status(machine: &Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    let is_alive = client.is_alive().await;
    let found = if is_alive {
        Some(client.eta_status().await.map_err(refused)?)
    } else {
        None
    };
    let line = found.as_ref().map_or_else(|| NO_DAEMON.to_owned(), line);
    if format.quiet {
        // The exit code is the answer.
    } else if format.json {
        output.print_json(&found.map_or_else(without_daemon, document));
    } else {
        output.print(&line);
    }
    Ok(if is_alive { 0 } else { NEEDS_ATTENTION })
}

fn without_daemon() -> StatusDocument<'static> {
    StatusDocument {
        error: Some("no daemon running"),
        ..StatusDocument::default()
    }
}

/// Only the sums, without the single jobs, which `status` has.
pub(super) fn document(found: EtaStatus) -> StatusDocument<'static> {
    let queue_clear = found.queue_clear.map(|clear| QueueClearEta {
        estimated_clear_seconds: clear.estimated_clear_seconds.map(rounded),
        job_estimates: None,
        ..clear
    });
    StatusDocument {
        enabled: found.enabled,
        error: None,
        lookback_days: found.lookback_days,
        min_samples: found.min_samples,
        queue_clear,
        samples: found.samples,
        store_built: found.store_built,
    }
}

/// To a quarter of a second.
fn rounded(seconds: f64) -> f64 {
    (seconds * 4.0).round() / 4.0
}

/// `etaStatusLine`
fn line(found: &EtaStatus) -> String {
    if !found.enabled {
        return "ETA: off".to_owned();
    }
    let Some(clear) = &found.queue_clear else {
        let built = if found.store_built { "built" } else { "not built" };
        let least = found.min_samples.filter(|least| *least > 0);
        let least = least.map(|least| format!(" of {least}")).unwrap_or_default();
        let recorded = found
            .samples
            .map(|samples| format!(", {samples}{least} finished jobs recorded"));
        let recorded = recorded.unwrap_or_default();
        return format!("ETA: enabled, store {built}{recorded}, not enough samples for an estimate");
    };
    // With at least one decimal, as Swift writes them.
    let seconds = |seconds: Option<f64>, what: &str| {
        seconds.map_or_else(|| format!("no {what}"), |seconds| format!("{seconds:?} s {what}"))
    };
    let estimate = clear.estimated_clear_seconds.map_or_else(
        || "not enough samples to estimate".to_owned(),
        |seconds| format!("{:?} s to clear", rounded(seconds)),
    );
    let confidence = clear.confidence.as_ref().map(EtaConfidence::as_str);
    let confidence = confidence.map(|confidence| format!(" (confidence: {confidence})"));
    format!(
        "ETA: {} samples, {}, {} — queue: {} jobs, capacity: {} jobs, {estimate}{}",
        clear.samples,
        seconds(clear.typical_duration_seconds, "typical"),
        seconds(clear.median_duration_seconds, "median"),
        clear.queue_depth,
        clear.effective_job_capacity,
        confidence.unwrap_or_default()
    )
}

async fn clear(machine: &Machine, change: EtaChange, output: &mut Output) -> Result<u8, Failure> {
    if !change.yes {
        let text = "would clear the ETA store's history (use --yes to confirm)";
        return Ok(would("clear", text, change.format, output));
    }
    let client = machine.client();
    if !client.is_alive().await {
        return Err(Failure::new(NO_DAEMON, RUNTIME));
    }
    client.eta_clear().await.map_err(refused)?;
    Ok(done("clear", "ok", "ETA store history cleared", change.format, output))
}

async fn rebuild(machine: &Machine, change: EtaChange, output: &mut Output) -> Result<u8, Failure> {
    if !change.yes {
        let text = "would rebuild the ETA store's history from finished-job timings (use --yes to confirm)";
        return Ok(would("rebuild", text, change.format, output));
    }
    let client = machine.client();
    if !client.is_alive().await {
        return Err(Failure::new(NO_DAEMON, RUNTIME));
    }
    let reply = client.eta_rebuild().await.map_err(refused)?;
    let (result, message) = if reply.rebuilt {
        ("ok", "ETA store history rebuilt")
    } else if reply.enabled {
        (
            "nothing",
            "nothing to rebuild: no persisted history or forge finished-job durations were found; stored history is \
             unchanged",
        )
    } else {
        (
            "nothing",
            "nothing to rebuild: ETA is off; set eta.enabled: true in config.yaml to record finished-job timings",
        )
    };
    Ok(done("rebuild", result, message, change.format, output))
}

/// Says what `--yes` would do. That is no failure, and `--quiet` does not hide it: nothing was done.
fn would(action: &str, text: &str, format: Format, output: &mut Output) -> u8 {
    if format.json {
        output.print_json(&ChangeDocument {
            action,
            message: "use --yes to confirm",
            result: "would",
        });
    } else {
        output.print(text);
    }
    0
}

fn done(action: &str, result: &str, message: &str, format: Format, output: &mut Output) -> u8 {
    if format.quiet {
        // The exit code is the answer.
    } else if format.json {
        output.print_json(&ChangeDocument {
            action,
            message,
            result,
        });
    } else {
        output.print(message);
    }
    0
}
