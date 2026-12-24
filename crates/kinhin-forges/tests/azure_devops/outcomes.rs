//! How a job went, also after Azure has forgotten it.

use kinhin_domain::{Forge as _, InstanceId, InstanceNaming, JobCorrelation, JobOutcome, JobResult};

use crate::{AGENTS, Connected, NONE, REQUESTS};

fn job(id: &str) -> JobCorrelation {
    JobCorrelation {
        job_id: Some(id.to_owned()),
        ..JobCorrelation::default()
    }
}

fn instance(name: &str) -> InstanceId {
    InstanceNaming::default().instance_id(name).unwrap()
}

fn seconds(outcome: &JobOutcome) -> Option<f64> {
    Some(outcome.completed_at?.seconds_since(outcome.started_at?))
}

// TelemetryForgeOutcomeGiteaAzureTests.testAzureFinishedRequestReportsItsVerdictAndTimes,
// testAzureJobNeverSeenRunningIsFoundByItsAgent, testAzureVerdictSurvivesAnUnreadableRequest and
// testAzureRunningOrMissingRequestHasNoVerdict
#[tokio::test]
async fn a_job_is_found_by_its_request_or_by_its_agent() {
    let connected = Connected::new(&[(
        REQUESTS,
        200,
        r#"{"value":[
          {"requestId":"not a number","result":3},
          {"requestId":70,"result":"failed","reservedAgent":{"name":"kinhin-abc"}},
          {"requestId":78,"result":"succeeded","reservedAgent":{"name":"kinhin-abcd"}},
          {"requestId":77,"result":"succeeded","reservedAgent":{"name":"kinhin-abc"},
           "assignTime":"2026-01-02T03:00:10Z","finishTime":"2026-01-02T03:00:40Z"},
          {"requestId":79,"assignTime":"2026-01-02T03:00:10Z"}]}"#,
    )])
    .await;
    let outcome = async |id| connected.forge.job_outcome(&job(id)).await.unwrap();
    assert_eq!(outcome("70").await.unwrap().result, Some(JobResult::Failure));
    assert_eq!(outcome("79").await, Some(JobOutcome::default()), "it still runs");
    assert_eq!(outcome("1").await, None);
    assert_eq!(outcome("odd").await, None);
    let nothing = connected.forge.job_outcome(&JobCorrelation::default()).await;
    assert_eq!(nothing.unwrap(), None);
    let asked = connected.requests().await;
    assert_eq!(asked, vec![format!("{REQUESTS}?completedRequestCount=100"); 3]);
    let log = connected.rig.log();
    let skipped = "warn azuredevops: skipped 1 job request(s) kinhin could not read";
    assert!(log.contains(&skipped.to_owned()), "{log:?}");

    let of = async |name| connected.forge.job_outcome_of_instance(&instance(name)).await.unwrap();
    let newest = of("kinhin-abc").await.unwrap();
    assert_eq!(
        (newest.result, seconds(&newest)),
        (Some(JobResult::Success), Some(30.0))
    );
    assert_eq!(of("kinhin-zzz").await, None);
}

// TelemetryForgeOutcomeGiteaAzureTests.testAzureVerdictIsTheDeletedAgentsLastJob
#[tokio::test]
async fn the_last_job_of_a_deleted_agent_is_remembered() {
    let connected = Connected::new(&[
        (
            AGENTS,
            200,
            r#"{"value":[{"id":5,"name":"kinhin-abc","status":"offline","enabled":false,
              "lastCompletedRequest":{"requestId":77,"result":"failed","assignTime":"2026-01-02T03:00:10Z",
                "finishTime":"2026-01-02T03:00:40Z"}}]}"#,
        ),
        (REQUESTS, 200, NONE),
        ("DELETE /acme/_apis/distributedtask/pools/12/agents/5", 204, ""),
    ])
    .await;
    assert_eq!(connected.forge.job_outcome(&job("77")).await.unwrap(), None);
    connected.forge.delete_runner("5").await.unwrap();
    let found = connected.forge.job_outcome(&job("77")).await.unwrap().unwrap();
    assert_eq!((found.result, seconds(&found)), (Some(JobResult::Failure), Some(30.0)));
    let by_agent = connected.forge.job_outcome_of_instance(&instance("kinhin-abc")).await;
    assert_eq!(by_agent.unwrap(), Some(found));
}

#[tokio::test]
async fn a_look_that_fails_is_an_error() {
    let connected = Connected::new(&[(REQUESTS, 403, "no")]).await;
    connected.forge.job_outcome(&job("77")).await.unwrap_err();
    connected
        .forge
        .job_outcome_of_instance(&instance("kinhin-1"))
        .await
        .unwrap_err();
}
