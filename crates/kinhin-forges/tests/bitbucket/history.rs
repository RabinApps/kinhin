//! The steps that finished a while ago.

use kinhin_domain::{FinishedJob, Forge as _, JobResult, Timestamp};

use crate::{Connected, PIPELINES, STEPS};

const PASSED: &str = r#"{"values":[{"uuid":"{p1}","build_number":9,"repository":{"full_name":"acme/api"},
    "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
    "created_on":"2026-10-02T09:59:00Z","completed_on":"2026-10-02T10:10:00Z"}]}"#;
const BUILD: &str = r#"{"values":[{"uuid":"{s1}","name":"Build",
    "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
    "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:04:00Z"}]}"#;

fn time(text: &str) -> Timestamp {
    Timestamp::parse_iso8601(text).unwrap()
}

async fn finished(connected: &Connected, limit: usize) -> Vec<FinishedJob> {
    let history = connected.forge.history().unwrap();
    let found = history.finished_jobs(time("2026-10-02T09:30:00Z"), limit).await;
    found.unwrap().unwrap()
}

fn ids(jobs: &[FinishedJob]) -> Vec<&str> {
    jobs.iter()
        .filter_map(|job| job.correlation.job_id.as_deref())
        .collect()
}

// BitbucketFinishedJobsTests.testFinishedJobsMapsCompletedStepsAndFiltersSince
#[tokio::test]
async fn the_steps_of_pipelines_that_passed_are_listed() {
    let connected = Connected::new(
        "acme/api",
        &[
            (PIPELINES, 200, PASSED),
            (
                STEPS,
                200,
                r#"{"values":[
                  {"uuid":"{s1}","name":"Build","state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:05:00Z"},
                  {"uuid":"{s2}","name":"Lint","state":{"name":"COMPLETED","result":{"name":"SKIPPED"}},
                   "started_on":"2026-10-02T10:05:30Z","completed_on":"2026-10-02T10:06:00Z"},
                  {"uuid":"{s3}","name":"Old","state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                   "started_on":"2026-10-02T09:00:00Z","completed_on":"2026-10-02T09:01:00Z"},
                  {"uuid":"{s4}","name":"Live","state":{"name":"IN_PROGRESS"}},
                  {"uuid":"{s5}","name":"Live","state":{"name":"IN_PROGRESS"},"started_on":"2026-10-02T10:00:00Z"},
                  {"uuid":"{s6}","state":{"name":"IN_PROGRESS"},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:01:00Z"},
                  {"uuid":"{s7}","state":{"name":"COMPLETED","result":{"name":"FAILED"}},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:03:00Z"},
                  {"uuid":"{s8}","state":{"name":"COMPLETED","result":{"name":"STOPPED"}},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:02:00Z"},
                  {"uuid":"{s9}","state":{"name":"COMPLETED","result":{"name":"LATER"}},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:01:00Z"}]}"#,
            ),
        ],
    )
    .await;
    let jobs = finished(&connected, 10).await;
    assert_eq!(ids(&jobs), ["{s2}", "{s1}", "{s7}", "{s8}", "{s9}"]);
    let results: Vec<_> = jobs.iter().map(|job| job.outcome.result).collect();
    assert_eq!(
        results,
        [
            Some(JobResult::Skip),
            Some(JobResult::Success),
            Some(JobResult::Failure),
            Some(JobResult::Cancellation),
            None
        ]
    );
    let build = &jobs[1];
    assert_eq!(build.correlation.run_id.as_deref(), Some("{p1}"));
    assert_eq!(build.correlation.repository.as_deref(), Some("acme/api"));
    assert_eq!(build.correlation.job_name.as_deref(), Some("Build"));
    assert_eq!(build.correlation.enqueued_at, Some(time("2026-10-02T09:59:00Z")));
    assert_eq!(build.outcome.started_at, Some(time("2026-10-02T10:00:00Z")));
    assert_eq!(build.outcome.completed_at, Some(time("2026-10-02T10:05:00Z")));
    assert_eq!(jobs[2].correlation.job_name.as_deref(), Some("{s7}"));
    assert_eq!(
        connected.requests().await,
        [
            format!("{PIPELINES}?status=PASSED&sort=-created_on&pagelen=100"),
            format!("{STEPS}?pagelen=100")
        ]
    );
}

// BitbucketFinishedJobsTests.testFinishedJobsSkipsPipelinesCompletedBeforeSince
#[tokio::test]
async fn a_pipeline_that_ended_before_is_skipped() {
    let connected = Connected::new(
        "acme/api",
        &[
            (
                PIPELINES,
                200,
                r#"{"values":[
                  {"uuid":"{old}","state":{"name":"COMPLETED"},
                   "created_on":"2026-09-01T09:00:00Z","completed_on":"2026-09-01T09:05:00Z"},
                  {"uuid":"{p1}","state":{"name":"COMPLETED"},"created_on":"2026-10-02T09:40:00Z"}]}"#,
            ),
            (STEPS, 200, BUILD),
        ],
    )
    .await;
    assert_eq!(ids(&finished(&connected, 10).await), ["{s1}"]);
    assert_eq!(connected.requests().await.len(), 2);
}

// BitbucketFinishedJobsTests.testFinishedJobsHonoursLimit
#[tokio::test]
async fn nothing_is_read_beyond_the_limit() {
    let connected = Connected::new(
        "acme/api",
        &[
            (
                PIPELINES,
                200,
                r#"{"values":[{"uuid":"{p1}","state":{"name":"COMPLETED"}},
                    {"uuid":"{p2}","state":{"name":"COMPLETED"}}]}"#,
            ),
            (STEPS, 200, BUILD),
        ],
    )
    .await;
    assert!(finished(&connected, 0).await.is_empty());
    assert!(connected.requests().await.is_empty());
    assert_eq!(finished(&connected, 1).await.len(), 1);
    assert_eq!(connected.requests().await.len(), 2);
}

// BitbucketFinishedJobsTests.testWorkspaceScopeReadsRecentRepositoriesAndSkipsForbidden
#[tokio::test]
async fn a_repository_that_is_closed_to_the_token_is_left_out() {
    let connected = Connected::new(
        "acme",
        &[
            (
                "GET /2.0/repositories/acme",
                200,
                r#"{"values":[{"full_name":"acme/closed"},{"full_name":"acme/api"},{"full_name":"acme/more"}]}"#,
            ),
            ("GET /2.0/repositories/acme/closed/pipelines/", 403, "no"),
            (PIPELINES, 200, PASSED),
            (STEPS, 200, BUILD),
        ],
    )
    .await;
    let jobs = finished(&connected, 1).await;
    assert_eq!(jobs[0].correlation.repository.as_deref(), Some("acme/api"));
    assert_eq!(
        connected.requests().await.len(),
        4,
        "the limit is met before the last one"
    );
    let log = connected.rig.log();
    assert!(
        log[0].starts_with("warn bitbucket: skipping finished history of acme/closed: Bitbucket forbidden (403)"),
        "{log:?}"
    );
    let since = time("2026-10-02T09:30:00Z");
    for request in [STEPS, PIPELINES] {
        connected.answer(request, 400, "odd");
        connected
            .forge
            .history()
            .unwrap()
            .finished_jobs(since, 1)
            .await
            .unwrap_err();
    }
    let unlisted = Connected::new("acme", &[]).await;
    unlisted
        .forge
        .history()
        .unwrap()
        .finished_jobs(since, 1)
        .await
        .unwrap_err();
}
