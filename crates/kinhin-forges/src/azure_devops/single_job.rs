//! The agents of an instance for one job (`isolation: strict`). Ported from `AzureDevOpsForge+SingleJob.swift`.
//!
//! A job can read the credential of its agent and start a second listener with it, which could take another job. So the
//! job waits in the guest until Azure gives that agent no other: a disabled agent keeps the job it has, and its own
//! credential cannot enable it again. The agent is deleted once it has no job, which ends the credential.

use std::collections::BTreeSet;

use async_trait::async_trait;
use kinhin_bootstrap::{AZURE_NOT_HELD_EXIT, AZURE_RELEASE_SCRIPT};
use kinhin_domain::{ForgeError, ForgeId, ForgeRunner, HeldJobState, HeldJobsForge};

use super::AzureDevOpsForge;
use super::models::Agent;
use crate::Error;

/// Disables those of `runners` that have their job and deletes those that are done with it. Returns the ids of the
/// deleted ones.
pub(super) async fn retire(forge: &AzureDevOpsForge, runners: &[ForgeRunner]) -> BTreeSet<String> {
    let wanted: BTreeSet<i64> = runners.iter().filter_map(|runner| runner.id.parse().ok()).collect();
    let mut gone = BTreeSet::new();
    if wanted.is_empty() {
        return gone;
    }
    if let Err(error) = retire_all(forge, &wanted, &mut gone).await {
        // Tried again at the next look.
        let text = format!("could not retire a single-job agent: {error}");
        warn(forge, &text);
    }
    gone
}

async fn retire_all(
    forge: &AzureDevOpsForge,
    wanted: &BTreeSet<i64>,
    gone: &mut BTreeSet<String>,
) -> Result<(), Error> {
    let AzureDevOpsForge {
        client, pool, memory, ..
    } = forge;
    let agents = client.agents(pool.id).await?.into_iter();
    for agent in agents.filter(|agent| wanted.contains(&agent.id)) {
        let has_finished = agent.last_completed_request.is_some();
        if agent.is_busy() {
            if agent.is_enabled() {
                if has_finished {
                    let text = format!("single-job agent {} was given a second job", agent.name);
                    warn(forge, &text);
                }
                client.disable_agent(pool, agent.id).await?;
            }
        } else if has_finished || !agent.is_enabled() {
            forge.delete_agent(agent.id).await?;
            memory.retire(&agent.name);
            gone.insert(agent.id.to_string());
        }
    }
    Ok(())
}

fn warn(forge: &AzureDevOpsForge, text: &str) {
    forge.client.services().log.warn(ForgeId::AzureDevOps.as_str(), text);
}

/// The agent `name` as Azure has it now.
async fn agent_now(forge: &AzureDevOpsForge, name: &str) -> Result<Option<Agent>, Error> {
    let agents = forge.client.fresh_agents(forge.pool.id).await?;
    Ok(agents.into_iter().find(|agent| agent.name == name))
}

#[async_trait]
impl HeldJobsForge for AzureDevOpsForge {
    async fn close_runner_holding_job(&self, runner_name: &str) -> Result<HeldJobState, ForgeError> {
        let mut agent = agent_now(self, runner_name).await?.filter(Agent::is_busy);
        if let Some(open) = agent.as_ref().filter(|agent| agent.is_enabled()) {
            self.client.disable_agent(&self.pool, open.id).await?;
            // Only what Azure then says counts.
            agent = agent_now(self, runner_name).await?;
        }
        Ok(match agent {
            Some(agent) if agent.last_completed_request.is_some() => HeldJobState::SecondJob,
            Some(agent) if agent.is_busy() && !agent.is_enabled() => HeldJobState::Closed,
            Some(_) | None => HeldJobState::Open,
        })
    }

    fn release_held_job_script(&self) -> String {
        AZURE_RELEASE_SCRIPT.to_owned()
    }

    fn not_held_exit(&self) -> i32 {
        AZURE_NOT_HELD_EXIT
    }
}
