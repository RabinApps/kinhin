//! What waits for an agent of the fleet, and what runs on one.

use kinhin_domain::Forge as _;

use crate::{Connected, REQUESTS};

// AzureDevOpsForgeTests.testRunnersAndJobsMapToTheUnifiedShape, testReservedAndUnsatisfiableRequestsAreNotDemand,
// AzureDevOpsClientTests.testJobRequestsKeepQueuedAndRunningOnes and
// TelemetryForgeOutcomeGiteaAzureTests.testAzureQueuedRequestCarriesIdentifiersAndQueueTime
#[tokio::test]
async fn only_jobs_that_demand_the_labels_are_ours() {
    let connected = Connected::new(&[(
        REQUESTS,
        200,
        r#"{"count":8,"value":[
          {"requestId":77,"jobName":"Open","queueTime":"2026-01-02T03:00:00Z","demands":["kinhin"],
           "definition":{"id":4,"name":"ios"},"owner":{"id":5,"name":"20260102.1"}},
          {"requestId":2,"demands":["kinhin"],"reservedAgent":{"name":"kinhin-9"}},
          {"requestId":3,"demands":["kinhin","Agent.OS -equals Windows_NT"]},
          {"requestId":4,"demands":["kinhin",{"name":"kinhin_docker","value":"true"}],"queueTime":7,"owner":"odd"},
          {"requestId":5,"demands":["linux"]},
          {"requestId":6,"jobName":"Test","assignTime":"2026-01-02T03:00:00Z","demands":[{"name":"kinhin"}],
           "reservedAgent":{"id":1,"name":"kinhin-1"},"definition":{"id":4,"name":"ios"},"owner":{"id":"6"}},
          {"requestId":7,"assignTime":"2026-01-02T03:00:00Z","demands":["kinhin"]},
          {"requestId":8,"assignTime":"2026-01-02T03:00:00Z","demands":["kinhin"],"result":"succeeded"}]}"#,
    )])
    .await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    let running = connected.forge.running_jobs().await.unwrap();
    assert_eq!(
        connected.requests().await,
        [format!("{REQUESTS}?completedRequestCount=0")]
    );

    let names: Vec<_> = queued.iter().map(|job| job.name.as_str()).collect();
    assert_eq!(names, ["Open", "azure-job"]);
    assert_eq!(
        (queued[0].repository.as_deref(), queued[1].repository.as_deref()),
        (Some("ios"), None)
    );
    let first = queued[0].correlation.as_ref().unwrap();
    assert_eq!(
        (first.job_id.as_deref(), first.run_id.as_deref()),
        (Some("77"), Some("5"))
    );
    assert_eq!(
        (first.workflow.as_deref(), first.job_name.as_deref()),
        (Some("ios"), Some("Open"))
    );
    assert!(first.enqueued_at.is_some() && first.started_at.is_none());
    let labels = ["kinhin", "kinhin_docker -equals true", "kinhin-docker"].map(str::to_owned);
    assert_eq!(queued[1].labels.as_deref(), Some(&labels[..]));

    let on: Vec<_> = running
        .iter()
        .map(|job| (job.name.as_str(), job.runner_name.as_deref()))
        .collect();
    assert_eq!(on, [("Test", Some("kinhin-1"))]);
    let run = running[0].correlation.as_ref().unwrap();
    assert_eq!(run.run_id.as_deref(), Some("6"));
}

#[tokio::test]
async fn a_list_that_cannot_be_read_is_an_error() {
    let connected = Connected::new(&[(REQUESTS, 200, r#"{"value":[{"requestId":"x"}]}"#)]).await;
    connected.forge.queued_jobs().await.unwrap_err();
    connected.forge.running_jobs().await.unwrap_err();
    connected.forge.pipeline_detail("kinhin-1", None).await.unwrap_err();
}
