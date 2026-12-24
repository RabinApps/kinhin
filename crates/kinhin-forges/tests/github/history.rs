//! The jobs that finished a while ago.

use kinhin_domain::{Forge as _, JobResult, PipelineStepState, Timestamp};

use crate::support::Route;
use crate::{Connected, jobs, runs};

const RUNS: &str = "GET /api/v3/repos/acme/web/actions/runs?status=completed&per_page=100&page=1";
const JOBS: &str = "GET /api/v3/repos/acme/web/actions/runs/5/jobs?per_page=100&page=1";

fn since() -> Timestamp {
    Timestamp::parse_iso8601("2026-10-02T09:30:00Z").unwrap()
}

// GitHubFinishedJobsTests.testFinishedJobsMapsCompletedJobsWithinSinceWithSteps
#[tokio::test]
async fn the_jobs_that_ended_are_listed_with_their_steps() {
    let connected = Connected::repository(&[
        (
            RUNS,
            200,
            r#"{"total_count":2,"workflow_runs":[{"id":5,"head_branch":"main","updated_at":"2026-10-02T10:12:00Z"},
                {"id":4,"head_branch":"main","updated_at":"2026-10-02T09:29:59Z"}]}"#,
        ),
        (
            JOBS,
            200,
            r#"{"total_count":4,"jobs":[
              {"id":11,"run_id":5,"name":"build","status":"completed","conclusion":"success",
               "started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:05:00Z",
               "steps":[{"name":"Checkout","status":"completed","conclusion":"success","number":1,
                         "started_at":"2026-10-02T10:00:01Z","completed_at":"2026-10-02T10:00:05Z"}]},
              {"id":12,"run_id":5,"name":"old","status":"completed","conclusion":"failure",
               "started_at":"2026-10-02T09:00:00Z","completed_at":"2026-10-02T09:01:00Z"},
              {"id":13,"run_id":5,"name":"live","status":"in_progress","conclusion":null,
               "started_at":"2026-10-02T10:06:00Z","completed_at":null},
              {"id":14,"run_id":5,"name":"skipped","status":"completed","conclusion":"skipped",
               "started_at":"2026-10-02T10:06:00Z","completed_at":null}]}"#,
        ),
    ])
    .await;
    let history = connected.forge.history().unwrap();
    assert_eq!(history.finished_jobs(since(), 0).await.unwrap(), Some(Vec::new()));
    let found = history.finished_jobs(since(), 10).await.unwrap().unwrap();
    // The run that changed last before `since` is not looked into.
    assert_eq!(connected.requests().await, [runs("completed"), jobs(5)]);
    let [job] = &*found else { panic!() };
    assert_eq!(job.correlation.run_id.as_deref(), Some("5"));
    assert_eq!(job.correlation.job_id.as_deref(), Some("11"));
    assert_eq!(job.correlation.repository.as_deref(), Some("acme/web"));
    assert_eq!(job.outcome.result, Some(JobResult::Success));
    assert_eq!(
        job.outcome.completed_at,
        Timestamp::parse_iso8601("2026-10-02T10:05:00Z")
    );
    assert_eq!(job.outcome.steps[0].name, "Checkout");
    assert_eq!(job.outcome.steps[0].state, PipelineStepState::Succeeded);
}

// GitHubFinishedJobsTests.testFinishedJobsReturnsNewestFirstAndHonoursLimit
#[tokio::test]
async fn no_more_runs_are_read_than_the_limit_needs() {
    const TABLE: &[Route] = &[
        (RUNS, 200, r#"{"total_count":2,"workflow_runs":[{"id":5},{"id":4}]}"#),
        (
            JOBS,
            200,
            r#"{"total_count":3,"jobs":[
              {"id":11,"run_id":5,"name":"a","status":"completed","conclusion":"success",
               "started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:03:00Z"},
              {"id":12,"run_id":5,"name":"b","status":"completed","conclusion":"success",
               "started_at":"2026-10-02T10:04:00Z","completed_at":"2026-10-02T10:10:00Z"},
              {"id":13,"run_id":5,"name":"c","status":"completed","conclusion":"success",
               "started_at":"2026-10-02T10:11:00Z","completed_at":"2026-10-02T10:12:00Z"}]}"#,
        ),
    ];
    let connected = Connected::repository(TABLE).await;
    let history = connected.forge.history().unwrap();
    let found = history.finished_jobs(since(), 2).await.unwrap().unwrap();
    let ids: Vec<_> = found.iter().map(|job| job.correlation.job_id.as_deref()).collect();
    assert_eq!(ids, [Some("13"), Some("12")]);
    // With more to find the next run is asked for, and there is none here.
    history.finished_jobs(since(), 4).await.unwrap_err();
    let without = Connected::repository(&[]).await;
    without
        .forge
        .history()
        .unwrap()
        .finished_jobs(since(), 4)
        .await
        .unwrap_err();
}
