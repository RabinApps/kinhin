//! `isolation: strict`: an agent whose job runs gets no other.

use kinhin_domain::{Forge as _, ForgeRunner, HeldJobState};

use crate::{AGENTS, Connected, NONE};

const AGENT: &str = "/acme/_apis/distributedtask/pools/12/agents/7";
const REGISTERED: &str = r#"{"value":[{"id":7,"name":"kinhin-1","status":"online"}]}"#;
const HAS_JOB: &str =
    r#"{"value":[{"id":7,"name":"kinhin-1","status":"online","enabled":true,"assignedRequest":{"requestId":5}}]}"#;
const CLOSED: &str =
    r#"{"value":[{"id":7,"name":"kinhin-1","status":"online","enabled":false,"assignedRequest":{"requestId":5}}]}"#;
const DONE: &str = r#"{"value":[{"id":7,"name":"kinhin-1","status":"online","enabled":false}]}"#;
const UNSEEN: &str = r#"{"value":[{"id":7,"name":"kinhin-1","enabled":true,"lastCompletedRequest":{"requestId":5}}]}"#;
const SECOND: &str = r#"{"value":[{"id":7,"name":"kinhin-1","enabled":true,"assignedRequest":{"requestId":6},
    "lastCompletedRequest":{"requestId":5}}]}"#;

impl Connected {
    /// Looks again at agent 7 a little later, now that the server lists `agents`.
    async fn retire(&self, agents: &'static str) -> Vec<String> {
        self.answer(AGENTS, 200, agents);
        self.rig.clock.advance(std::time::Duration::from_secs(3));
        let runners = [ForgeRunner::online("7", "kinhin-1", false)];
        let gone = self.forge.retire_single_job_runners(&runners).await;
        gone.into_iter().collect()
    }

    fn accept_changes(&self) {
        self.answer("PATCH /acme/_apis/distributedtask/pools/12/agents/7", 200, "{}");
        self.answer("DELETE /acme/_apis/distributedtask/pools/12/agents/7", 204, "");
    }
}

// AzureDevOpsForgeTests.testAStrictAgentIsDisabledWhileItRunsAndDeletedOnlyAfter
#[tokio::test]
async fn an_agent_is_closed_while_its_job_runs_and_deleted_after_it() {
    let connected = Connected::new(&[]).await;
    connected.accept_changes();
    let (patch, delete) = (format!("PATCH {AGENT}"), format!("DELETE {AGENT}"));
    assert!(connected.retire(REGISTERED).await.is_empty());
    assert!(connected.changes().await.is_empty(), "it has no job yet");
    assert!(connected.retire(HAS_JOB).await.is_empty());
    assert_eq!(connected.changes().await, [&*patch]);
    let received = connected.server.received_requests().await.unwrap();
    assert_eq!(received.last().unwrap().body, br#"{"enabled":false,"id":7}"#);
    assert!(connected.retire(CLOSED).await.is_empty(), "never while the job runs");
    assert_eq!(connected.changes().await.len(), 1);
    // A second listener may keep it connected.
    assert_eq!(connected.retire(DONE).await, ["7"]);
    assert_eq!(connected.changes().await, [&*patch, &*delete]);
    let names = ["kinhin-1".to_owned(), "kinhin-2".to_owned()];
    let finished = connected.forge.runners_reported_finished(&names).await;
    assert_eq!(finished.into_iter().collect::<Vec<_>>(), ["kinhin-1"]);
}

// AzureDevOpsForgeTests.testAStrictAgentWhoseJobNoPollSawIsDeleted and testOtherAgentsInThePoolAreLeftAlone
#[tokio::test]
async fn an_agent_whose_job_nobody_saw_is_deleted_and_no_other() {
    let connected = Connected::new(&[]).await;
    connected.accept_changes();
    assert_eq!(connected.retire(UNSEEN).await, ["7"]);
    assert_eq!(connected.changes().await, [format!("DELETE {AGENT}")]);
    let asked = connected.requests().await.len();
    for id in ["8", "not a number"] {
        let other = [ForgeRunner::online(id, "kinhin-2", true)];
        assert!(connected.forge.retire_single_job_runners(&other).await.is_empty());
    }
    assert_eq!(connected.changes().await.len(), 1);
    assert!(connected.requests().await.len() <= asked + 1);
}

#[tokio::test]
async fn a_second_job_and_a_failure_are_warned_about() {
    let connected = Connected::new(&[]).await;
    connected.answer("DELETE /acme/_apis/distributedtask/pools/12/agents/7", 403, "no");
    assert!(connected.retire(SECOND).await.is_empty());
    let log = connected.rig.log();
    assert_eq!(
        log[0],
        "warn azuredevops: single-job agent kinhin-1 was given a second job"
    );
    let start = "warn azuredevops: could not retire a single-job agent: Azure DevOps";
    assert!(log[1].starts_with(start), "{log:?}");
    assert!(connected.retire(DONE).await.is_empty(), "the record is still there");
    let agents = "GET /acme/_apis/distributedtask/pools/12/agents";
    connected.answer(agents, 403, "no");
    connected.rig.clock.advance(std::time::Duration::from_secs(3));
    let runners = [ForgeRunner::online("7", "kinhin-1", false)];
    assert!(connected.forge.retire_single_job_runners(&runners).await.is_empty());
    let failures = connected
        .rig
        .log()
        .iter()
        .filter(|line| line.starts_with(start))
        .count();
    assert_eq!(failures, 3);
    let forge = connected.forge.held_jobs().unwrap();
    forge.close_runner_holding_job("kinhin-1").await.unwrap_err();
    connected.answer(AGENTS, 200, HAS_JOB);
    let refused = forge.close_runner_holding_job("kinhin-1").await;
    refused.unwrap_err();
}

// AzureDevOpsForge.closeRunnerHoldingJob
#[tokio::test]
async fn a_held_job_may_run_once_azure_says_that_the_agent_is_closed() {
    let connected = Connected::new(&[]).await;
    connected.accept_changes();
    let forge = connected.forge.held_jobs().unwrap();
    for (agents, expected) in [
        (NONE, HeldJobState::Open),
        (REGISTERED, HeldJobState::Open),
        // The server took the change, but does not show it yet.
        (HAS_JOB, HeldJobState::Open),
        (CLOSED, HeldJobState::Closed),
        (SECOND, HeldJobState::SecondJob),
    ] {
        connected.answer(AGENTS, 200, agents);
        assert_eq!(forge.close_runner_holding_job("kinhin-1").await.unwrap(), expected);
    }
    assert_eq!(connected.changes().await.len(), 2, "only an open one is closed");
    let agents = "GET /acme/_apis/distributedtask/pools/12/agents";
    connected.answer(agents, 403, "no");
    forge.close_runner_holding_job("kinhin-1").await.unwrap_err();
    assert_eq!(forge.not_held_exit(), 3);
    assert!(forge.release_held_job_script().contains("released"));
}
