//! `cleanup`. `CleanupCommand.swift`.

use kinhin_daemon::{Cleanup, CleanupPlan, CleanupTargets};
use serde::Serialize;
use tokio::task::spawn_blocking;

use crate::arguments::{CleanupArguments, CleanupParts};
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// The `--json` document. The names are a contract: add, never rename. `notes` is not in Swift's.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Report<'a> {
    empty: bool,
    /// Always false: a document only reports.
    will_delete: bool,
    targets: Targets,
    vms: Vec<&'a str>,
    #[serde(rename = "scratchVMs")]
    scratch_vms: &'a [String],
    outside_runners: Vec<&'a str>,
    images: Vec<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    cache_bytes: Option<u64>,
    summary: String,
    notes: &'a [String],
}

#[derive(Serialize)]
struct Targets {
    vms: bool,
    image: bool,
    cache: bool,
}

impl<'a> Report<'a> {
    fn new(plan: &'a CleanupPlan) -> Self {
        let instances = |is_outside: bool| {
            let instances = plan.instances.iter();
            let instances = instances.filter(|instance| instance.keeps_runner_outside == is_outside);
            instances.map(|instance| instance.name.as_str()).collect()
        };
        Self {
            empty: plan.is_empty(),
            will_delete: false,
            targets: Targets {
                vms: plan.targets.instances,
                image: plan.targets.images,
                cache: plan.targets.cache,
            },
            vms: instances(false),
            scratch_vms: &plan.scratch_vms,
            outside_runners: instances(true),
            images: plan.images.iter().map(|(_, name)| name.as_str()).collect(),
            cache_bytes: plan.cache_bytes,
            summary: plan.describe(false),
            notes: &plan.notes,
        }
    }
}

/// Shows what kinhin left on this machine, and removes it with `--yes`. Exits with 1 when something of that stays.
pub(super) async fn run(machine: Machine, asked: CleanupArguments, output: &mut Output) -> Result<u8, Failure> {
    if asked.json && asked.mode.yes {
        let text = "--json reports only; drop it to run `kinhin cleanup --yes` for real";
        return Err(Failure::new(text, USAGE));
    }
    let daemon = machine.client();
    let (workshop, writer) = machine.workshop()?;
    let log = workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let done = clean(&Cleanup { workshop, daemon }, asked, output).await;
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    done
}

async fn clean(cleanup: &Cleanup, asked: CleanupArguments, output: &mut Output) -> Result<u8, Failure> {
    let refused = |why: kinhin_daemon::Refusal| Failure::new(why.into_reason(), RUNTIME);
    let plan = cleanup.plan(targets(asked)).await.map_err(refused)?;
    if asked.json {
        output.print_json(&Report::new(&plan));
        return Ok(0);
    }
    for note in &plan.notes {
        output.warn(note);
    }
    if plan.is_empty() {
        output.print("nothing to clean up");
        return Ok(0);
    }
    output.print(&plan.describe(asked.mode.yes));
    if !asked.mode.yes {
        let text = "\nnothing was deleted; re-run with --yes to remove the above (stop the fleet first: kinhin stop)";
        output.print(text);
        return Ok(0);
    }
    let left = cleanup.execute(&plan).await.map_err(refused)?;
    for text in &left {
        output.warn(text);
    }
    if left.is_empty() {
        output.print("done");
        return Ok(0);
    }
    output.note("not everything was removed; see the warnings above");
    Ok(NEEDS_ATTENTION)
}

/// Everything, unless a part is named.
const fn targets(asked: CleanupArguments) -> CleanupTargets {
    let CleanupParts { vms, image, cache } = asked.parts;
    let is_all = asked.all || !(vms || image || cache);
    CleanupTargets {
        instances: is_all || vms,
        images: is_all || image,
        cache: is_all || cache,
    }
}
