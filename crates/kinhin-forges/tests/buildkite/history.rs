//! The jobs that finished a while ago.

use kinhin_domain::{FinishedJob, Forge as _, JobResult, Timestamp};
use wiremock::matchers::{path, query_param};
use wiremock::{Mock, ResponseTemplate};

use crate::Connected;

const BUILDS: &str = "GET /v2/organizations/acme/builds";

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

// BuildkiteFinishedJobsTests.testFinishedJobsMapsPassedScriptJobsInCluster
#[tokio::test]
async fn the_jobs_that_passed_in_the_cluster_are_listed() {
    let connected = Connected::new(
        &[],
        &[(
            BUILDS,
            200,
            r#"[{"pipeline":{"slug":"ios","name":"iOS"},"number":12,"state":"passed",
              "finished_at":"2026-10-02T10:06:00Z","jobs":[
              {"id":"j1","type":"script","name":"Test","state":"passed","exit_status":0,"cluster_id":"c-1",
               "runnable_at":"2026-10-02T09:59:00Z",
               "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:05:00Z"},
              {"id":"j2","type":"script","name":"Failed","state":"failed","exit_status":1,"cluster_id":"c-1",
               "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:04:00Z"},
              {"id":"j3","type":"waiter","name":"Wait","state":"passed","cluster_id":"c-1",
               "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:01:00Z"},
              {"id":"j4","type":"script","name":"Other cluster","state":"passed","exit_status":0,
               "cluster_id":"c-other","started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:05:00Z"},
              {"id":"j5","type":"script","name":"Old","state":"passed","exit_status":0,"cluster_id":"c-1",
               "started_at":"2026-10-02T09:00:00Z","finished_at":"2026-10-02T09:01:00Z"},
              {"id":"j6","type":"script","name":"No times","state":"passed","exit_status":0,"cluster_id":"c-1"},
              {"id":"j7","type":"script","state":"passed","exit_status":0,"started_at":"2026-10-02T10:00:00Z"}
            ]}]"#,
        )],
    )
    .await;
    let jobs = finished(&connected, 10).await;
    assert_eq!(ids(&jobs), ["j1"]);
    let FinishedJob { correlation, outcome } = &jobs[0];
    assert_eq!(correlation.run_id.as_deref(), Some("12"));
    assert_eq!(correlation.repository.as_deref(), Some("ios"));
    assert_eq!(correlation.workflow.as_deref(), Some("ios"));
    assert_eq!(correlation.job_name.as_deref(), Some("Test"));
    assert_eq!(correlation.enqueued_at, Some(time("2026-10-02T09:59:00Z")));
    assert_eq!(outcome.result, Some(JobResult::Success));
    assert_eq!(outcome.started_at, Some(time("2026-10-02T10:00:00Z")));
    assert_eq!(outcome.completed_at, Some(time("2026-10-02T10:05:00Z")));
    assert_eq!(correlation.completed_at, outcome.completed_at);
    assert_eq!(
        connected.requests().await,
        [format!(
            "{BUILDS}?state=passed&finished_from=2026-10-02T09%3A30%3A00Z&per_page=100"
        )]
    );
}

// BuildkiteFinishedJobsTests.testFinishedJobsFollowsPaginationLinks, testFinishedJobsSortsNewestFirstAndHonoursLimit and
// testFinishedJobsReturnsEmptyWithoutRequestWhenLimitIsZero
#[tokio::test]
async fn the_newest_of_all_pages_come_first() {
    let connected = Connected::new(
        &[],
        &[(
            BUILDS,
            200,
            r#"[{"pipeline":{"slug":"ios"},"number":2,"state":"passed","jobs":[
                {"id":"j2","type":"script","state":"passed","exit_status":0,"cluster_id":"c-1",
                 "started_at":"2026-10-02T10:05:00Z","finished_at":"2026-10-02T10:10:00Z"},
                {"id":"j3","type":"script","state":"passed","exit_status":0,"cluster_id":"c-1",
                 "started_at":"2026-10-02T10:05:00Z","finished_at":"2026-10-02T10:11:00Z"}]}]"#,
        )],
    )
    .await;
    let next = format!(
        "<{}/v2/organizations/acme/builds?page=2>; rel=\"next\"",
        connected.server.uri()
    );
    let first = r#"[{"pipeline":{"slug":"ios"},"number":1,"state":"passed","jobs":[
        {"id":"j1","type":"script","state":"passed","exit_status":0,"cluster_id":"c-1",
         "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:03:00Z"}]}]"#;
    Mock::given(path("/v2/organizations/acme/builds"))
        .and(query_param("state", "passed"))
        .respond_with(
            ResponseTemplate::new(200)
                .set_body_string(first)
                .insert_header("link", &*next),
        )
        .with_priority(1)
        .mount(&connected.server)
        .await;
    assert!(finished(&connected, 0).await.is_empty());
    assert!(connected.requests().await.is_empty());
    assert_eq!(ids(&finished(&connected, 10).await), ["j3", "j2", "j1"]);
    assert_eq!(ids(&finished(&connected, 2).await), ["j3", "j2"]);
    let without = Connected::new(&[], &[]).await;
    let since = time("2026-10-02T09:30:00Z");
    without
        .forge
        .history()
        .unwrap()
        .finished_jobs(since, 1)
        .await
        .unwrap_err();
}
