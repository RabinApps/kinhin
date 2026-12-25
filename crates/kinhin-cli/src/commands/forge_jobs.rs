//! `requeue` and `skip`. `RunCommands.requeueQueuedJobs` and `RunCommands.skipQueuedJobs`.

use kinhin_domain::ForgeId;
use kinhin_schema::rpc::{ForgeId as WireForge, ForgeJobsRequest, RpcMethod};

use super::control::refused;
use crate::arguments::ForgeJobs;
use crate::failure::{Failure, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// What happens to the queued jobs of a forge.
#[derive(Clone, Copy, Debug)]
pub(super) enum Change {
    Requeue,
    Skip,
}

impl Change {
    const fn method(self) -> RpcMethod {
        match self {
            Self::Requeue => RpcMethod::RequeueQueuedJobs,
            Self::Skip => RpcMethod::SkipQueuedJobs,
        }
    }

    /// What it would do, and what it did.
    const fn words(self) -> (&'static str, &'static str) {
        match self {
            Self::Requeue => ("requeue", "requeued"),
            Self::Skip => ("skip", "skipped"),
        }
    }
}

/// Without `--yes` it only says what it would do.
pub(super) async fn run(
    machine: &Machine,
    change: Change,
    asked: &ForgeJobs,
    output: &mut Output,
) -> Result<u8, Failure> {
    let forge = ForgeId::from_raw(&asked.forge).ok_or_else(|| {
        let known: Vec<_> = ForgeId::ALL.iter().map(|forge| forge.as_str()).collect();
        let (forge, known) = (&asked.forge, known.join(", "));
        let text = format!("unknown forge '{forge}'; available: {known}, or add one in config first");
        Failure::new(text, USAGE)
    })?;
    let (name, (would, did)) = (forge.display_name(), change.words());
    if !asked.yes {
        output.print(&format!(
            "would {would} the queued jobs of '{name}' (use --yes to confirm)"
        ));
        return Ok(0);
    }
    let client = machine.client();
    if !client.is_alive().await {
        let text = "no daemon running; requeue/skip works while a daemon is active";
        return Err(Failure::new(text, RUNTIME));
    }
    let asked = ForgeJobsRequest {
        forge: WireForge::from(forge.as_str().to_owned()),
    };
    client.command_with(change.method(), &asked).await.map_err(refused)?;
    output.print(&format!("{did} queued jobs for '{name}'"));
    Ok(0)
}
