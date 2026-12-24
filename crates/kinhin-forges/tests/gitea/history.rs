//! The jobs that finished a while ago.

use kinhin_domain::{FinishedJob, Forge as _, JobResult, PipelineStepState, Timestamp};
use kinhin_forges::gitea::GiteaServer;
use wiremock::matchers::path_regex;
use wiremock::{Mock, ResponseTemplate};

use crate::{Connected, actions};

const JOBS: &str = "GET /api/v1/repos/acme/web/actions/jobs";

async fn finished(connected: &Connected, limit: usize) -> Option<Vec<FinishedJob>> {
    let since = Timestamp::parse_iso8601("2026-10-02T09:30:00Z").unwrap();
    connected
        .forge
        .history()
        .unwrap()
        .finished_jobs(since, limit)
        .await
        .unwrap()
}

fn ids(jobs: Option<Vec<FinishedJob>>) -> Vec<String> {
    let jobs = jobs.unwrap().into_iter();
    jobs.filter_map(|job| job.correlation.job_id).collect()
}

fn page(number: usize) -> String {
    actions(&format!(
        "/jobs?status=success&page={number}&limit=50&sort=id&order=desc"
    ))
}

fn job(id: usize, day: &str) -> String {
    format!(
        r#"{{"id":{id},"run_id":{id},"name":"x","status":"completed","conclusion":"success",
            "started_at":"{day}T10:00:00Z","completed_at":"{day}T10:02:00Z"}}"#
    )
}

const NEW: &str = "2026-10-02";
const OLD: &str = "2026-09-01";

/// The number of the page that `request` asks for.
fn number(request: &str) -> usize {
    let (_, rest) = request.split_once("&page=").unwrap();
    rest.split('&').next().unwrap().parse().unwrap()
}

// GiteaFinishedJobsTests.testFinishedJobsMapsRecentGiteaJobsWithSteps
#[tokio::test]
async fn the_jobs_that_went_well_are_listed_with_their_steps() {
    let connected = Connected::repository(&[(
        JOBS,
        200,
        r#"{"total_count":2,"jobs":[
          {"id":12,"run_id":7,"name":"build","status":"completed","conclusion":"success",
           "created_at":"2026-10-02T09:59:00Z","started_at":"2026-10-02T10:00:00Z",
           "completed_at":"2026-10-02T10:05:00Z",
           "url":"https://gitea.example.com/api/v1/repos/acme/api/actions/jobs/12",
           "steps":[{"name":"Build","number":1,"status":"success"},
                    {"name":"Checkout","number":0,"status":"completed","conclusion":"success",
                     "started_at":"2026-10-02T10:00:01Z","completed_at":"2026-10-02T10:00:05Z"}]},
          {"id":11,"name":"old","status":"success",
           "started_at":"2026-10-02T09:00:00Z","completed_at":"2026-10-02T09:01:00Z"},
          {"id":10,"started_at":"2026-10-02T10:00:00Z"},
          {"started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:01:00Z"}]}"#,
    )])
    .await;
    assert_eq!(finished(&connected, 0).await, Some(Vec::new()));
    let jobs = finished(&connected, 10).await.unwrap();
    assert_eq!(connected.requests().await, [page(1)]);
    let [job] = &*jobs else { panic!() };
    assert_eq!(job.correlation.job_id.as_deref(), Some("12"));
    assert_eq!(job.correlation.run_id.as_deref(), Some("7"));
    assert_eq!(job.correlation.repository.as_deref(), Some("acme/api"));
    assert_eq!(job.correlation.job_name.as_deref(), Some("build"));
    assert!(job.correlation.enqueued_at.is_some());
    assert_eq!(job.outcome.result, Some(JobResult::Success));
    assert_eq!(
        job.outcome.completed_at,
        Timestamp::parse_iso8601("2026-10-02T10:05:00Z")
    );
    let steps: Vec<_> = job.outcome.steps.iter().map(|step| (&*step.name, step.state)).collect();
    let passed = PipelineStepState::Succeeded;
    assert_eq!(steps, [("Checkout", passed), ("Build", passed)]);
    assert!(job.outcome.steps[0].finished_at.is_some());
}

// GiteaFinishedJobsTests.testFinishedJobsReadsNewestPagesFromAscendingOlderGitea
#[tokio::test]
async fn an_old_gitea_has_the_newest_jobs_last() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", |request| {
        let page = number(request);
        let day = if page < 3 { OLD } else { NEW };
        let jobs: Vec<_> = (1..=2).map(|index| job(page * 10 + index, day)).collect();
        (200, format!(r#"{{"total_count":8,"jobs":[{}]}}"#, jobs.join(",")))
    })
    .await;
    assert_eq!(ids(finished(&connected, 10).await).len(), 4);
    assert_eq!(connected.requests().await, [page(1), page(4), page(3), page(2)]);
    assert_eq!(ids(finished(&connected, 2).await).len(), 2);
    assert_eq!(connected.requests().await.len(), 6);
}

#[tokio::test]
async fn a_new_gitea_has_them_first() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.27.0", |request| {
        let page = number(request);
        let day = if page < 3 { NEW } else { OLD };
        let jobs: Vec<_> = (1..=2).map(|index| job(1000 - page * 10 - index, day)).collect();
        (200, format!(r#"{{"total_count":80,"jobs":[{}]}}"#, jobs.join(",")))
    })
    .await;
    assert_eq!(ids(finished(&connected, 10).await).len(), 4);
    assert_eq!(connected.requests().await, [page(1), page(2), page(3)]);
    let idle = Connected::new(GiteaServer::Gitea, "acme/web", "1.27.0", |_| {
        let jobs = [job(2, OLD), job(1, OLD)];
        (200, format!(r#"{{"total_count":80,"jobs":[{}]}}"#, jobs.join(",")))
    })
    .await;
    assert!(ids(finished(&idle, 10).await).is_empty());
    assert_eq!(idle.requests().await.len(), 1);
}

#[tokio::test]
async fn the_number_of_jobs_can_be_in_a_header() {
    let connected = Connected::repository(&[]).await;
    for (header, pages) in [("2", 2), ("x", 1)] {
        connected.server.reset().await;
        let body = format!(r#"{{"jobs":[{}]}}"#, job(1, NEW));
        Mock::given(path_regex("/jobs$"))
            .respond_with(
                ResponseTemplate::new(200)
                    .set_body_string(body)
                    .insert_header("x-total-count", header),
            )
            .mount(&connected.server)
            .await;
        assert_eq!(ids(finished(&connected, 10).await), ["1"]);
        assert_eq!(connected.server.received_requests().await.unwrap().len(), pages);
    }
}

// GiteaFinishedJobsTests.testOrgScopeUsesOrgJobsPathAndReadsRepositoryFromJobURL, testOldGiteaNotFoundReturnsNil and
// testForgejoDoesNotReadJobsEndpoint
#[tokio::test]
async fn a_server_that_cannot_say_has_no_history() {
    let old = Connected::repository(&[]).await;
    assert_eq!(finished(&old, 10).await, None);
    let forgejo = Connected::new(GiteaServer::Forgejo, "acme/web", "15.0.0", |_| (400, String::new())).await;
    assert_eq!(finished(&forgejo, 10).await, None);
    assert!(forgejo.requests().await.is_empty());
    let organization = Connected::new(GiteaServer::Gitea, "acme", "1.25.5", |request| {
        assert!(request.starts_with("GET /api/v1/orgs/acme/actions/jobs?"));
        (200, r#"{"jobs":[]}"#.to_owned())
    })
    .await;
    assert_eq!(finished(&organization, 10).await, Some(Vec::new()));
    let since = Timestamp::parse_iso8601("2026-10-02T09:30:00Z").unwrap();
    for (status, body) in [(400, "odd"), (200, "[]")] {
        let broken = Connected::new(GiteaServer::Gitea, "acme", "1.25.5", move |_| (status, body.to_owned())).await;
        broken
            .forge
            .history()
            .unwrap()
            .finished_jobs(since, 1)
            .await
            .unwrap_err();
    }
    let half = Connected::new(GiteaServer::Gitea, "acme", "1.25.5", |request| {
        let status = if number(request) == 1 { 200 } else { 400 };
        (status, format!(r#"{{"total_count":2,"jobs":[{}]}}"#, job(1, NEW)))
    })
    .await;
    half.forge
        .history()
        .unwrap()
        .finished_jobs(since, 10)
        .await
        .unwrap_err();
}
