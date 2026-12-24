//! The jobs that finished a while ago.

use kinhin_domain::{Forge as _, JobResult, Timestamp};

use crate::{Connected, NONE, REQUESTS};

fn since() -> Timestamp {
    Timestamp::parse_iso8601("2026-10-02T09:30:00Z").unwrap()
}

// AzureDevOpsFinishedJobsTests.testFinishedJobsMapsRecentMatchingRequestsAndHonoursSinceAndLimit
#[tokio::test]
async fn the_newest_jobs_of_the_fleet_are_listed() {
    let connected = Connected::new(&[(
        REQUESTS,
        200,
        r#"{"value":[
          {"requestId":1,"assignTime":"2026-10-02T10:00:00Z","finishTime":"2026-10-02T10:05:00Z","result":"succeeded",
           "demands":["kinhin"]},
          {"requestId":2,"jobName":"Test","assignTime":"2026-10-02T10:00:00Z","finishTime":"2026-10-02T10:10:00Z",
           "result":"failed","demands":["kinhin"],"owner":{"id":8}},
          {"requestId":3,"assignTime":"2026-10-02T10:00:00Z","finishTime":"2026-10-02T10:15:00Z","result":"succeeded",
           "demands":["linux"]},
          {"requestId":4,"assignTime":"2026-10-02T08:00:00Z","finishTime":"2026-10-02T09:00:00Z","result":"succeeded",
           "demands":["kinhin"]},
          {"requestId":5,"assignTime":"2026-10-02T10:20:00Z","demands":["kinhin"]},
          {"requestId":7,"finishTime":"2026-10-02T10:30:00Z","result":"canceled","demands":["kinhin"]},
          {"requestId":6,"jobName":"Deploy","assignTime":"2026-10-02T10:15:00Z","finishTime":"2026-10-02T10:20:00Z",
           "result":"succeeded","demands":["kinhin"],"owner":{"id":12},"definition":{"name":"ios-app"}}]}"#,
    )])
    .await;
    let history = connected.forge.history().unwrap();
    let jobs = history.finished_jobs(since(), 2).await.unwrap().unwrap();
    assert_eq!(
        connected.requests().await,
        [format!("{REQUESTS}?completedRequestCount=100")]
    );
    let ids: Vec<_> = jobs.iter().map(|job| job.correlation.job_id.as_deref()).collect();
    assert_eq!(ids, [Some("6"), Some("2")]);
    let (newest, second) = (&jobs[0], &jobs[1]);
    assert_eq!(newest.correlation.run_id.as_deref(), Some("12"));
    assert_eq!(newest.correlation.repository.as_deref(), Some("ios-app"));
    assert_eq!(newest.correlation.job_name.as_deref(), Some("Deploy"));
    assert_eq!(newest.correlation.completed_at, newest.outcome.completed_at);
    assert_eq!(newest.outcome.result, Some(JobResult::Success));
    assert_eq!(second.outcome.result, Some(JobResult::Failure));
}

// AzureDevOpsFinishedJobsTests.testFinishedJobsCapsCompletedRequestWindowAt200, testFinishedJobsZeroLimitMakesNoRequest and
// testFinishedJobsMissingPoolEndpointReturnsNil
#[tokio::test]
async fn at_most_200_are_asked_for() {
    let connected = Connected::new(&[(REQUESTS, 200, NONE)]).await;
    let history = connected.forge.history().unwrap();
    assert_eq!(history.finished_jobs(since(), 0).await.unwrap(), Some(Vec::new()));
    assert!(connected.requests().await.is_empty());
    assert_eq!(history.finished_jobs(since(), 500).await.unwrap(), Some(Vec::new()));
    assert_eq!(
        connected.requests().await,
        [format!("{REQUESTS}?completedRequestCount=200")]
    );
    connected.answer(REQUESTS, 403, "no");
    history.finished_jobs(since(), 10).await.unwrap_err();
    let without = Connected::new(&[]).await;
    assert_eq!(
        without
            .forge
            .history()
            .unwrap()
            .finished_jobs(since(), 10)
            .await
            .unwrap(),
        None
    );
}
