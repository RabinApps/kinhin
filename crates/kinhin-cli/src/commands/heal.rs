//! `heal`. `HealCommand.swift`, without the history of a daemon that has ended.

use std::time::Duration;

use kinhin_daemon::{Client, Error, Workshop};
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{HealingEvent, HealingEventOutcome, HealingEventSource, HealingSnapshot};
use serde::Serialize;
use serde_json::Value;

use super::control::refused;
use super::status::timestamp;
use crate::arguments::{Decision, Format};
use crate::failure::{Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;

const NO_DAEMON: &str = "no daemon running; the healing agent runs with the daemon (kinhin daemon install)";
/// How many closed events are shown.
const RECENT: usize = 10;

/// What `--json` prints.
#[derive(Serialize)]
struct Document<'a> {
    #[serde(skip_serializing_if = "Option::is_none")]
    advisor: Option<&'a str>,
    automatic: bool,
    /// Whether one answered. Without one there are no events.
    daemon: bool,
    enabled: bool,
    events: Vec<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    message: Option<&'a str>,
    pending: Vec<Value>,
    surfaced: Vec<Value>,
}

impl<'a> Document<'a> {
    fn new(found: &'a HealingSnapshot, message: Option<&'a str>) -> Self {
        let only = |outcome| with(found, outcome).map(with_dates).collect();
        Self {
            advisor: found.advisor.as_deref(),
            automatic: found.automatic,
            daemon: message.is_none(),
            enabled: found.enabled,
            events: found.events.iter().map(with_dates).collect(),
            message,
            pending: only(&HealingEventOutcome::Pending),
            surfaced: only(&HealingEventOutcome::Surfaced),
        }
    }
}

/// `event` with dates that a script can read, instead of the numbers of the RPC.
fn with_dates(event: &HealingEvent) -> Value {
    let mut document = serde_json::to_value(event).unwrap_or(Value::Null);
    for (key, date) in [("createdAt", event.created_at), ("updatedAt", event.updated_at)] {
        document
            .as_object_mut()
            .map(|fields| fields.insert(key.to_owned(), date.timestamp().to_iso8601().into()));
    }
    document
}

fn with<'a>(
    found: &'a HealingSnapshot,
    outcome: &'static HealingEventOutcome,
) -> impl Iterator<Item = &'a HealingEvent> {
    found.events.iter().filter(move |event| event.outcome == *outcome)
}

/// The `--json` document.
pub(super) async fn document(client: &Client, workshop: &Workshop) -> Result<Value, Failure> {
    if !client.is_alive().await {
        return Ok(without_daemon(workshop));
    }
    let found = client.healing_status().await.map_err(refused)?;
    Ok(serde_json::to_value(Document::new(&found, None)).unwrap_or_default())
}

fn without_daemon(workshop: &Workshop) -> Value {
    let healing = workshop.config().ok().map(|config| config.healing);
    // The defaults of the config.
    let nothing = HealingSnapshot {
        advisor: None,
        automatic: healing.as_ref().is_none_or(|healing| healing.auto.as_str() == "safe"),
        enabled: healing.as_ref().is_none_or(|healing| healing.enabled),
        events: Vec::new(),
    };
    serde_json::to_value(Document::new(&nothing, Some(NO_DAEMON))).unwrap_or_default()
}

/// Exits with 0 when nothing waits for the user, and 1 when something does or no daemon runs.
pub(super) async fn show(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    if !client.is_alive().await {
        if format.json && !format.quiet {
            let (workshop, _) = machine.workshop()?;
            output.print_json(&without_daemon(&workshop));
        } else if !format.quiet {
            output.print(NO_DAEMON);
        }
        return Ok(NEEDS_ATTENTION);
    }
    let now = timestamp(machine.clock.wall())?;
    let found = client.healing_status().await.map_err(refused)?;
    if format.quiet {
        // The exit code is the answer.
    } else if format.json {
        output.print_json(&Document::new(&found, None));
    } else {
        output.print(&view(&found, now));
    }
    let waits = [HealingEventOutcome::Pending, HealingEventOutcome::Surfaced];
    let is_healthy = !found.events.iter().any(|event| waits.contains(&event.outcome));
    Ok(if is_healthy { 0 } else { NEEDS_ATTENTION })
}

/// The policy, what waits for the user, then what happened.
fn view(found: &HealingSnapshot, now: Timestamp) -> String {
    if !found.enabled {
        return "healing is off (healing.enabled: false in config.yaml)".to_owned();
    }
    let mode = if found.automatic {
        "safe fixes run on their own"
    } else {
        "every fix waits for approval"
    };
    let advisor = found.advisor.as_ref().map(|name| format!("{name} advises on the rest"));
    let advisor = advisor.unwrap_or_else(|| "rules only".to_owned());
    let mut lines = vec![format!("healing: {mode}; {advisor}")];
    let waiting = |outcome| with(found, outcome).map(|event| line(event, None)).collect();
    let open = [
        HealingEventOutcome::Pending,
        HealingEventOutcome::Running,
        HealingEventOutcome::Surfaced,
    ];
    let closed = found.events.iter().filter(|event| !open.contains(&event.outcome));
    let sections: [(&str, Vec<String>); 3] = [
        (
            "waiting for approval (kinhin heal approve ID):",
            waiting(&HealingEventOutcome::Pending),
        ),
        (
            "needs you (kinhin heal dismiss ID once handled):",
            waiting(&HealingEventOutcome::Surfaced),
        ),
        (
            "recent:",
            closed.take(RECENT).map(|event| line(event, Some(now))).collect(),
        ),
    ];
    for (title, events) in sections.into_iter().filter(|(_, events)| !events.is_empty()) {
        lines.extend([String::new(), title.to_owned()]);
        lines.extend(events);
    }
    if found.events.is_empty() {
        lines.push("nothing to heal".to_owned());
    }
    lines.join("\n")
}

fn line(event: &HealingEvent, now: Option<Timestamp>) -> String {
    let when = now.map(|now| {
        let age = age(now.seconds_since(event.updated_at.timestamp()));
        format!("{} {age} ago  ", event.outcome.as_str())
    });
    let why = event.explanation.as_ref();
    let why = why.filter(|why| event.source == HealingEventSource::Advisor && !why.is_empty());
    let why = why.map(|why| format!("\n      advisor: {why}"));
    let (when, why) = (when.unwrap_or_default(), why.unwrap_or_default());
    format!("  {}  {when}{}{why}", event.id, event.detail)
}

/// `40s`, `12m`, `3h` or `2d`.
fn age(seconds: f64) -> String {
    match Duration::try_from_secs_f64(seconds).unwrap_or_default().as_secs() {
        seconds @ 0..60 => format!("{seconds}s"),
        seconds @ 60..3_600 => format!("{}m", seconds / 60),
        seconds @ 3_600..86_400 => format!("{}h", seconds / 3_600),
        seconds => format!("{}d", seconds / 86_400),
    }
}

/// Exits with 0 when the daemon did it, 1 when there is none, 2 when there is no such event, and 4 when it refused.
pub(super) async fn decide(machine: &Machine, decision: &Decision, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    if !client.is_alive().await {
        output.print(NO_DAEMON);
        return Ok(NEEDS_ATTENTION);
    }
    let (id, approve) = match decision {
        Decision::Approve { id } => (id, true),
        Decision::Dismiss { id } => (id, false),
    };
    client.healing_decide(id, approve).await.map_err(|error| match error {
        // Only its text tells it from other refusals.
        Error::Rejected(why) if why.contains("is not a healing event") => Failure::new(why, USAGE),
        error => refused(error),
    })?;
    output.print(&if approve {
        format!("approved {id}; it runs in the background — follow it with kinhin heal")
    } else {
        format!("dismissed {id}")
    });
    Ok(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `HealCommandTests`
    #[test]
    fn ages_are_short() {
        for (seconds, text) in [
            (-5.0, "0s"),
            (59.9, "59s"),
            (60.0, "1m"),
            (3_600.0, "1h"),
            (200_000.0, "2d"),
        ] {
            assert_eq!(age(seconds), text);
        }
    }
}
