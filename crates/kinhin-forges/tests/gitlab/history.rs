//! The jobs that finished a while ago.

use kinhin_domain::{Forge as _, JobResult, Timestamp};

use crate::Connected;

const PAGE: &str = "/jobs?scope%5B%5D=success&per_page=100&page=";

fn since() -> Timestamp {
    Timestamp::parse_iso8601("2026-10-02T09:30:00Z").unwrap()
}

fn job(id: usize, finished: &str) -> String {
    format!(
        r#"{{"id":{id},"name":"build","created_at":"2026-10-02T08:59:00.000Z",
            "started_at":"2026-10-02T09:00:00.000Z","finished_at":"2026-10-02T{finished}.000Z","pipeline":{{"id":9}}}}"#
    )
}

/// The ids of the jobs `finished_jobs` finds.
async fn ids(connected: &Connected, limit: usize) -> Vec<String> {
    let found = connected.forge.history().unwrap().finished_jobs(since(), limit).await;
    let jobs = found.unwrap().unwrap().into_iter();
    jobs.filter_map(|job| job.correlation.job_id).collect()
}

// GitLabFinishedJobsTests.testFinishedJobsListsSuccessfulJobsWithinSince
#[tokio::test]
async fn the_jobs_that_went_well_are_listed() {
    let connected = Connected::new("acme/api", &[], |_| {
        let jobs = [
            job(55, "10:01:00"),
            job(54, "09:01:00"),
            r#"{"id":53,"name":"x"}"#.to_owned(),
        ];
        (200, format!("[{}]", jobs.join(",")))
    })
    .await;
    assert!(ids(&connected, 0).await.is_empty());
    let found = connected.forge.history().unwrap().finished_jobs(since(), 10).await;
    let jobs = found.unwrap().unwrap();
    assert_eq!(connected.requests().await, [format!("GET /api/v4/projects/7{PAGE}1")]);
    let [job] = &*jobs else { panic!() };
    assert_eq!(job.correlation.run_id.as_deref(), Some("9"));
    assert_eq!(job.correlation.job_id.as_deref(), Some("55"));
    assert_eq!(job.correlation.repository.as_deref(), Some("acme/api"));
    assert_eq!(job.outcome.result, Some(JobResult::Success));
    assert_eq!(job.outcome.started_at, Timestamp::parse_iso8601("2026-10-02T09:00:00Z"));
    assert_eq!(
        job.outcome.completed_at,
        Timestamp::parse_iso8601("2026-10-02T10:01:00Z")
    );
    assert_eq!(job.correlation.completed_at, job.outcome.completed_at);
}

#[tokio::test]
async fn pages_are_read_until_one_is_old() {
    let connected = Connected::new("acme/api", &[], |request| {
        let (_, page) = request.rsplit_once('=').unwrap();
        let page: usize = page.parse().unwrap();
        let time = if page < 3 { "10:00:00" } else { "09:00:00" };
        let jobs: Vec<_> = (0..100).map(|index| job(page * 1000 + index, time)).collect();
        (200, format!("[{}]", jobs.join(",")))
    })
    .await;
    assert_eq!(ids(&connected, 500).await.len(), 200);
    assert_eq!(connected.requests().await.len(), 3);
    let endless = Connected::new("acme/api", &[], |_| {
        let jobs: Vec<_> = (0..100).map(|index| job(index, "10:00:00")).collect();
        (200, format!("[{}]", jobs.join(",")))
    })
    .await;
    assert_eq!(ids(&endless, 3).await.len(), 3);
    assert_eq!(endless.requests().await.len(), 5);
}

#[tokio::test]
async fn a_project_of_a_group_that_cannot_be_read_is_left_out() {
    let group = |status| {
        Connected::new("acme", &[], move |request| {
            if request.starts_with("GET /api/v4/groups/3/projects") {
                let projects = r#"[{"id":1,"path_with_namespace":"acme/a"},{"id":2,"path_with_namespace":"acme/b"}]"#;
                (200, projects.to_owned())
            } else if request.starts_with("GET /api/v4/projects/1/") {
                (403, "no".to_owned())
            } else {
                (status, format!("[{}]", job(1, "10:00:00")))
            }
        })
    };
    let connected = group(200).await;
    assert_eq!(ids(&connected, 10).await, ["1"]);
    let log = connected.rig.log().join("\n");
    assert!(
        log.contains("warn gitlab: skipping jobs of acme/a: GitLab forbidden (403)"),
        "{log}"
    );
    for (status, message) in [
        (404, "GitLab forbidden (403)"),
        (401, "GitLab rejected the access token"),
    ] {
        let connected = group(status).await;
        let found = connected.forge.history().unwrap().finished_jobs(since(), 10).await;
        let error = found.unwrap_err().to_string();
        assert!(error.starts_with(message), "{error}");
    }
    let unlisted = Connected::new("acme", &[], |_| (400, String::new())).await;
    unlisted
        .forge
        .history()
        .unwrap()
        .finished_jobs(since(), 10)
        .await
        .unwrap_err();
    let single = Connected::project(&[]).await;
    single
        .forge
        .history()
        .unwrap()
        .finished_jobs(since(), 10)
        .await
        .unwrap_err();
}
