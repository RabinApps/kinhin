//! `status`.

use std::time::SystemTime;

use kinhin_daemon::{Error, SetupError};
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{EtaStatus, FleetStatus};
use serde::Serialize;

use super::{VERSION, eta};
use crate::arguments::Format;
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;
use crate::report::{queue_age, report};

/// What `--json` prints: the fleet, and what scripts look at also at the top. What is not known is left out.
/// `StatusDocument.swift`.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct StatusDocument<'a> {
    daemon_running: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    fleet: Option<&'a FleetStatus>,
    #[serde(skip_serializing_if = "Option::is_none")]
    running: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    paused: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    auto_resume: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    draining: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    running_tasks: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    poll_interval: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    queue_age_seconds: Option<i64>,
    /// Only while the daemon estimates. Swift's document has a place for it and leaves it out.
    #[serde(skip_serializing_if = "Option::is_none")]
    eta: Option<eta::StatusDocument<'static>>,
}

impl<'a> StatusDocument<'a> {
    fn new(fleet: Option<&'a FleetStatus>, eta: Option<EtaStatus>, now: Timestamp) -> Self {
        Self {
            daemon_running: fleet.is_some(),
            fleet,
            running: fleet.map(|fleet| fleet.running),
            paused: fleet.map(|fleet| fleet.paused),
            auto_resume: fleet.and_then(|fleet| fleet.auto_resume),
            draining: fleet.and_then(|fleet| fleet.draining),
            running_tasks: fleet.and_then(|fleet| fleet.running_tasks),
            poll_interval: fleet.and_then(|fleet| fleet.poll_interval),
            queue_age_seconds: fleet.and_then(|fleet| queue_age(fleet, now)),
            eta: eta.map(eta::document),
        }
    }
}

/// Exits with 0 when a daemon answers, whatever its fleet does, and 1 when there is none.
pub(super) async fn run(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    // Only "nobody listens" means that no daemon runs. Everything else is a failure.
    let fleet = match machine.client().status(true).await {
        Ok(fleet) => Some(fleet),
        Err(Error::ConnectionFailed { .. }) => None,
        Err(error) => return Err(error.into()),
    };
    let now = timestamp(machine.clock.wall())?;
    match &fleet {
        _ if format.quiet => {}
        fleet if format.json => {
            // A daemon that has no answer to this one has no estimates.
            let eta = match fleet {
                Some(_) => machine.client().eta_status().await.ok(),
                None => None,
            };
            let eta = eta.filter(|eta| eta.enabled);
            output.print_json(&StatusDocument::new(fleet.as_ref(), eta, now));
        }
        Some(fleet) => {
            output.print(&report(fleet, now));
            warn_about_another_version(&machine, output).await;
        }
        None => {
            output.print("daemon: not running");
            warn_about_config(machine, output)?;
        }
    }
    Ok(if fleet.is_some() { 0 } else { NEEDS_ATTENTION })
}

/// `Daemon.versionMismatchNote`.
async fn warn_about_another_version(machine: &Machine, output: &mut Output) {
    // A daemon that ended meanwhile has no version to compare.
    let Ok(ping) = machine.client().ping().await else {
        return;
    };
    if ping.version.as_deref() != Some(VERSION) {
        let running = ping.version.unwrap_or_else(|| "an older build".to_owned());
        output.warn(&format!(
            "the daemon runs {running}, this kinhin is {VERSION} — run `kinhin daemon restart`"
        ));
    }
}

/// Without a daemon nobody else says that the config is wrong. Swift shows here how many instances there is room for, too.
fn warn_about_config(machine: Machine, output: &mut Output) -> Result<(), Failure> {
    let (workshop, _) = machine.workshop()?;
    match workshop.config() {
        Ok(_) | Err(SetupError::NoConfig(_)) => {}
        Err(error) => output.warn(&format!("could not read the config ({error}); capacity is not shown")),
    }
    Ok(())
}

pub(super) fn timestamp(time: SystemTime) -> Result<Timestamp, Failure> {
    let seconds = time.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default();
    Timestamp::from_unix_seconds(seconds.as_secs_f64())
        .map_err(|error| Failure::new(format!("the clock of this machine is wrong: {error}"), NEEDS_ATTENTION))
}
