//! `status`.

use std::time::SystemTime;

use kinhin_daemon::{Cleanup, Client, Error, Orphans, Room, SetupError};
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{EtaStatus, FleetStatus};
use serde::Serialize;
use serde_json::Value;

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

/// The fleet of the daemon, or `None` when none runs. Only "nobody listens" means that. Everything else is a failure.
async fn fleet(client: &Client) -> Result<Option<FleetStatus>, Failure> {
    match client.status(true).await {
        Ok(fleet) => Ok(Some(fleet)),
        Err(Error::ConnectionFailed { .. }) => Ok(None),
        Err(error) => Err(error.into()),
    }
}

async fn described(client: &Client, fleet: Option<&FleetStatus>, now: Timestamp) -> Value {
    // A daemon that has no answer to this one has no estimates.
    let eta = match fleet {
        Some(_) => client.eta_status().await.ok(),
        None => None,
    };
    let eta = eta.filter(|eta| eta.enabled);
    serde_json::to_value(StatusDocument::new(fleet, eta, now)).unwrap_or_default()
}

/// The `--json` document.
pub(super) async fn document(client: &Client, now: Timestamp) -> Result<Value, Failure> {
    let fleet = fleet(client).await?;
    Ok(described(client, fleet.as_ref(), now).await)
}

/// Exits with 0 when a daemon answers, whatever its fleet does, and 1 when there is none.
pub(super) async fn run(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    let fleet = fleet(&client).await?;
    let now = timestamp(machine.clock.wall())?;
    match &fleet {
        _ if format.quiet => {}
        fleet if format.json => output.print_json(&described(&client, fleet.as_ref(), now).await),
        Some(fleet) => {
            output.print(&report(fleet, now));
            warn_about_another_version(&machine, output).await;
        }
        None => {
            output.print("daemon: not running");
            show_the_rest(machine, client, output).await?;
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

/// Without a daemon nobody else says how many instances there is room for, that the config is wrong, and what still runs.
async fn show_the_rest(machine: Machine, daemon: Client, output: &mut Output) -> Result<(), Failure> {
    let (workshop, _) = machine.workshop()?;
    match workshop.config() {
        Ok(config) => workshop
            .room(&config)
            .iter()
            .flat_map(room)
            .for_each(|line| output.print(&line)),
        Err(SetupError::NoConfig(_)) => {}
        Err(error) => output.warn(&format!("could not read the config ({error}); capacity is not shown")),
    }
    match (Cleanup { workshop, daemon }).orphans().await {
        Ok(orphans) => {
            for line in lines_of(&orphans) {
                output.print(&line);
            }
            for why in &orphans.unseen {
                output.warn(why);
            }
        }
        // That is no reason to say less about the daemon.
        Err(error) => output.warn(&format!(
            "could not check for orphaned instances: {}",
            error.into_reason()
        )),
    }
    Ok(())
}

/// The instances that no daemon manages, below a title. `RunCommands.orphanScan`, which goes by the name alone, and
/// `CleanupCommand.outsideOrphans`.
fn lines_of(orphans: &Orphans) -> Vec<String> {
    let instances = orphans.instances.iter().map(|found| {
        let outside = if found.keeps_runner_outside {
            ", its runner is on this machine"
        } else {
            ""
        };
        format!("  {}  {}{outside}", found.name, found.runtime.as_str())
    });
    let scratch = orphans.scratch_vms.iter();
    let scratch = scratch.map(|name| format!("  {name}  of an image that is being made, or was"));
    let strays = orphans.strays.iter();
    let strays = strays.map(|name| format!("  {name}  (no record says that kinhin made it)"));
    let rows: Vec<_> = instances.chain(scratch).chain(strays).collect();
    let title = (!rows.is_empty()).then(|| "orphaned kinhin instances (daemon not managing them):".to_owned());
    title.into_iter().chain(rows).collect()
}

fn room(room: &Room) -> Vec<String> {
    let (capacity, each) = (&room.capacity, room.runners_each);
    let (instances, slots, limit) = (
        capacity.max_concurrent,
        capacity.job_slots,
        &capacity.binding_constraint,
    );
    let mut lines = vec![
        format!("capacity: {instances} concurrent VM(s) available (binding: {limit})"),
        format!("job slots:  {slots} concurrent jobs ({instances} instance(s), up to {each} runner(s) each)"),
    ];
    // Only builds with Xcode need that much, so containers can have less.
    if let Some(memory) = room.vm_memory_gb.filter(|memory| each >= 3 && *memory < 8) {
        lines.push(format!(
            "  note: {each} runners per VM with {memory} GB/VM risks memory contention — Xcode jobs want ~2-3 GB each"
        ));
    }
    lines
}

pub(super) fn timestamp(time: SystemTime) -> Result<Timestamp, Failure> {
    let seconds = time.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default();
    Timestamp::from_unix_seconds(seconds.as_secs_f64())
        .map_err(|error| Failure::new(format!("the clock of this machine is wrong: {error}"), NEEDS_ATTENTION))
}

#[cfg(test)]
mod tests {
    use kinhin_schema::rpc::DoctorReplyCapacity;

    use super::*;

    #[test]
    fn many_runners_in_a_small_vm_are_worth_a_note() {
        let lines = |runners_each, vm_memory_gb| {
            let capacity = DoctorReplyCapacity {
                binding_constraint: "cpu".to_owned(),
                fits: true,
                job_slots: 2 * runners_each,
                max_concurrent: 2,
                runners_per_vm_ignored: false,
            };
            room(&Room {
                capacity,
                runners_each,
                vm_memory_gb,
            })
        };
        let expected = [
            "capacity: 2 concurrent VM(s) available (binding: cpu)",
            "job slots:  6 concurrent jobs (2 instance(s), up to 3 runner(s) each)",
            "  note: 3 runners per VM with 7 GB/VM risks memory contention — Xcode jobs want ~2-3 GB each",
        ];
        assert_eq!(lines(3, Some(7)), expected);
        for (runners, memory) in [(3, Some(8)), (2, Some(7)), (3, None)] {
            assert_eq!(lines(runners, memory).len(), 2);
        }
    }
}
