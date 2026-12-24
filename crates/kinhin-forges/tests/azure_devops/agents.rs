//! The agents of a pool, and when one that disconnected is gone.

use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeRunner};

use crate::{AGENTS, Connected, NONE};

const DELETE: &str = "DELETE /acme/_apis/distributedtask/pools/12/agents/1";
const ONLINE: &str = r#"{"value":[{"id":1,"name":"kinhin-1","status":"online"},
    {"id":2,"name":"kinhin-2","status":"online","assignedRequest":{"requestId":7}},
    {"id":36,"name":"anchor","status":"offline"}]}"#;
const OFFLINE: &str = r#"{"value":[{"id":1,"name":"kinhin-1","status":"offline"},
    {"id":2,"name":"kinhin-2","status":"offline","assignedRequest":{"requestId":7}},
    {"id":36,"name":"anchor","status":"offline"}]}"#;

impl Connected {
    async fn names(&self) -> Vec<String> {
        let runners = self.forge.runners().await.unwrap().into_iter();
        runners.map(|runner| runner.name).collect()
    }

    /// Lets the last answer grow too old, and `seconds` pass.
    fn wait(&self, seconds: u64) {
        self.rig.clock.advance(Duration::from_secs(seconds));
    }
}

// AzureDevOpsForgeTests.testRunnersAndJobsMapToTheUnifiedShape and
// AzureDevOpsClientTests.testListsAgentsWithTheirAssignedRequest
#[tokio::test]
async fn an_agent_is_busy_while_it_has_a_request() {
    let connected = Connected::new(&[(AGENTS, 200, ONLINE)]).await;
    let runner = |id: &str, name: &str, busy| ForgeRunner::online(id, name, busy);
    let anchor = ForgeRunner {
        online: false,
        ..runner("36", "anchor", false)
    };
    let expected = [runner("1", "kinhin-1", false), runner("2", "kinhin-2", true), anchor];
    assert_eq!(connected.forge.runners().await.unwrap(), expected);
    // Every instance asks, so one answer is good for a moment.
    assert_eq!(connected.forge.runners().await.unwrap(), expected);
    let list = format!("{AGENTS}?includeAssignedRequest=true&includeLastCompletedRequest=true");
    assert_eq!(connected.requests().await, [&*list]);
    assert_eq!(connected.forge.fresh_runners().await.unwrap(), expected);
    assert_eq!(connected.requests().await, [list.clone(), list]);
}

// AzureDevOpsForgeTests.testAnAgentSeenOnlineThatStaysOfflineIsReapedAndReportedGone,
// testAnIdleOfflineAgentIsReapedSoonerThanABusyOne and testAnOfflinePlaceholderAgentIsNeverReapedOrCountedOnline
#[tokio::test]
async fn an_agent_that_stays_away_is_gone_and_its_record_deleted() {
    let connected = Connected::new(&[(AGENTS, 200, ONLINE)]).await;
    connected.answer(DELETE, 204, "");
    let all = ["kinhin-1", "kinhin-2", "anchor"];
    assert_eq!(connected.names().await, all);
    connected.answer(AGENTS, 200, OFFLINE);
    connected.wait(5);
    assert_eq!(connected.names().await, all);
    connected.wait(14);
    assert_eq!(connected.names().await, all, "it may only have missed a beat");
    assert!(connected.changes().await.is_empty());
    connected.wait(3);
    assert_eq!(connected.names().await, all[1..]);
    assert_eq!(connected.changes().await, [DELETE]);
    // The server still lists it. It is not deleted twice.
    connected.wait(3);
    assert_eq!(connected.names().await, all[1..]);
    assert_eq!(connected.changes().await, [DELETE]);
    connected.wait(60);
    assert_eq!(connected.names().await, ["anchor"], "the busy one had longer");
    let failed = "warn azuredevops: deleting the stale offline agent kinhin-2 failed";
    assert!(!connected.rig.log().iter().any(|line| line.starts_with(failed)));
    connected.wait(3600);
    assert_eq!(connected.names().await, ["anchor"], "one that never connected stays");
}

// AzureDevOpsForgeTests.testAnAgentThatComesBackOnlineIsNeverReaped
#[tokio::test]
async fn an_agent_that_comes_back_starts_anew() {
    let connected = Connected::new(&[]).await;
    for (status, seconds) in [(ONLINE, 10), (OFFLINE, 10), (ONLINE, 10), (OFFLINE, 10), (OFFLINE, 10)] {
        connected.answer(AGENTS, 200, status);
        assert_eq!(connected.names().await.len(), 3);
        connected.wait(seconds);
    }
    assert!(connected.changes().await.is_empty());
}

#[tokio::test]
async fn a_record_that_cannot_be_deleted_is_only_warned_about() {
    let connected = Connected::new(&[(AGENTS, 200, ONLINE)]).await;
    connected.names().await;
    connected.answer(AGENTS, 200, OFFLINE);
    connected.answer(DELETE, 403, "no");
    connected.wait(5);
    connected.names().await;
    connected.wait(20);
    assert_eq!(connected.names().await, ["kinhin-2", "anchor"]);
    let log = connected.rig.log();
    let start = "warn azuredevops: deleting the stale offline agent kinhin-1 failed: Azure DevOps forbidden (403)";
    assert!(log.last().unwrap().starts_with(start), "{log:?}");
}

// AzureDevOpsForgeTests.testDeletingARunnerDeletesTheAgent and
// AzureDevOpsClientTests.testDeletingAnAgentThatIsGoneSucceeds
#[tokio::test]
async fn deleting_a_runner_deletes_the_agent() {
    let connected = Connected::new(&[(AGENTS, 200, NONE)]).await;
    connected.answer(DELETE, 204, "");
    connected.forge.delete_runner("1").await.unwrap();
    let list = format!("{AGENTS}?includeAssignedRequest=true&includeLastCompletedRequest=true");
    // The list is read first, for how the agent's last job went.
    assert_eq!(connected.requests().await, [list, DELETE.to_owned()]);
    // Gone already is as good, also when the list cannot be read.
    connected.answer(AGENTS, 404, "");
    connected.forge.delete_runner("9").await.unwrap();
    let log = connected.rig.log();
    let gone = "info azuredevops: agent 9 is already gone from pool Mac Fleet";
    assert!(log.contains(&gone.to_owned()), "{log:?}");
    connected.forge.delete_runner("../1").await.unwrap_err();
    connected.answer(DELETE, 403, "no");
    connected.forge.delete_runner("1").await.unwrap_err();
}
