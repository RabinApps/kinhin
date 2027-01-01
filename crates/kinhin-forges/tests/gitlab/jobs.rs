//! What waits and what runs.

use std::sync::Arc;
use std::sync::atomic::{AtomicU16, Ordering};

use kinhin_domain::{Forge as _, ForgeError, JobCorrelation, JobResult};

use crate::Connected;
use crate::support::{owned, route};

const PROJECTS: &str = "GET /api/v4/groups/3/projects?include_subgroups=true&archived=false&with_shared=false\
                        &simple=true&order_by=last_activity_at&last_activity_after=2026-12-23T12%3A30%3A45Z\
                        &per_page=100&page=1";

/// `GET /api/v4/projects/<project>/jobs` for a status.
fn list(project: u32, status: &str, page: u32) -> String {
    format!("GET /api/v4/projects/{project}/jobs?scope%5B%5D={status}&per_page=100&page={page}")
}

fn job(id: usize, tags: &str) -> String {
    format!(r#"{{"id":{id},"name":"job-{id}","tag_list":[{tags}]}}"#)
}

async fn names(connected: &Connected) -> Vec<String> {
    let jobs = connected.forge.queued_jobs().await.unwrap();
    jobs.into_iter().map(|job| job.name).collect()
}

// TelemetryForgeOutcomeTests.testGitLabQueuedJobCarriesIdentifiersAndTimes
#[tokio::test]
async fn a_queued_job_says_what_it_is_part_of() {
    let connected = Connected::project(&[(
        "GET /api/v4/projects/7/jobs",
        200,
        r#"[{"id":42,"name":"build","tag_list":["macos"],"ref":"main","commit":{"id":"abc"},
             "pipeline":{"id":55,"source":"push","ref":"main"},"created_at":"2026-12-24T12:00:00.000Z",
             "started_at":null}]"#,
    )])
    .await;
    let jobs = connected.forge.queued_jobs().await.unwrap();
    let [job] = &*jobs else { panic!("{jobs:?}") };
    assert_eq!(
        (job.name.as_str(), job.repository.as_deref()),
        ("build", Some("acme/api"))
    );
    assert_eq!(
        (job.git_ref.as_deref(), job.sha.as_deref()),
        (Some("main"), Some("abc"))
    );
    assert_eq!(job.labels, Some(owned(&["macos"])));
    assert_eq!(
        (job.is_fork, job.fork_known, job.runner_name.as_deref()),
        (false, true, None)
    );
    let correlation = job.correlation.as_ref().unwrap();
    assert_eq!(correlation.run_id.as_deref(), Some("55"));
    assert_eq!(correlation.job_id.as_deref(), Some("42"));
    assert_eq!(correlation.job_name.as_deref(), Some("build"));
    assert_eq!(correlation.repository.as_deref(), Some("acme/api"));
    assert_eq!(correlation.enqueued_at.unwrap().to_iso8601(), "2026-12-24T12:00:00Z");
    assert_eq!(correlation.started_at, None);
    assert_eq!(connected.requests().await, [list(7, "pending", 1)]);
}

// GitLabForgeTests.testQueuedJobsNeedEveryJobTagServedByAPool, testQueuedJobsFallBackToAccountLabelsWithoutPools,
// testReplacingPoolLabelsChangesDemandFilter and ForgeRelabelTests.testGitLabFiltersByTheServedLabels
#[tokio::test]
async fn a_job_is_the_fleets_when_it_serves_every_tag() {
    let answer = |_: &str| {
        let tags = [
            r#""macos""#,
            r#""macos","kinhin-host""#,
            r#""docker""#,
            "",
            r#""MacOS""#,
            r#""macos","gpu""#,
        ];
        let jobs: Vec<_> = tags.iter().enumerate().map(|(id, tags)| job(id, tags)).collect();
        (200, format!(r#"[{},{{"id":9,"name":"job-9"}}]"#, jobs.join(",")))
    };
    let pools = Connected::new("acme/api", &["macos", "kinhin-host"], answer).await;
    assert_eq!(names(&pools).await, ["job-0", "job-1", "job-4"]);
    let account = Connected::new("acme/api", &[], answer).await;
    assert_eq!(names(&account).await, ["job-0", "job-4"]);
    let relabeled = pools.forge.relabeled(&[], &owned(&["docker"])).unwrap();
    assert_eq!(relabeled.queued_jobs().await.unwrap()[0].name, "job-2");
    assert_eq!(names(&pools).await.len(), 3);
}

// GitLabForge.swift, a size that the fleet does not serve
#[tokio::test]
async fn a_size_over_the_limit_is_still_a_job_of_the_fleet() {
    let answer = |_: &str| {
        let jobs = [
            r#""macos","kinhin-cpu-1""#,
            r#""macos","kinhin-cpu-999""#,
            r#""macos","gpu""#,
        ];
        let jobs: Vec<_> = jobs.iter().enumerate().map(|(id, tags)| job(id, tags)).collect();
        (200, format!("[{}]", jobs.join(",")))
    };
    let sizes = Connected::new("acme/api", &["macos", "kinhin-cpu-1"], answer).await;
    assert_eq!(names(&sizes).await, ["job-0", "job-1"]);
    let none = Connected::new("acme/api", &["macos"], answer).await;
    assert_eq!(names(&none).await, [""; 0]);
}

// GitLabClientTests.testJobOriginComesFromThePipelineSourceAndEitherRef and testMergeRequestPipelinesAreFlagged
#[tokio::test]
async fn the_ref_of_a_merge_request_may_hold_a_forks_code() {
    let answer = |_: &str| {
        let origins = [
            r#""ref":"main","pipeline":{"source":"push","ref":"main"}"#,
            r#""ref":"feature","pipeline":{"source":"merge_request_event"}"#,
            r#""ref":"refs/merge-requests/1/head","pipeline":{"source":"parent_pipeline"}"#,
            r#""pipeline":{"source":"parent_pipeline","ref":"refs/merge-requests/1/merge"}"#,
            r#""ref":"","pipeline":{}"#,
            r#""ref":"main""#,
            r#""ref":null"#,
        ];
        let jobs = origins.iter().enumerate();
        let jobs: Vec<_> = jobs
            .map(|(id, origin)| format!(r#"{{"id":{id},"name":"j","tag_list":["macos"],{origin}}}"#))
            .collect();
        (200, format!("[{}]", jobs.join(",")))
    };
    let connected = Connected::new("acme/api", &[], answer).await;
    let (known, fork) = ((false, true), (true, true));
    let expected = [known, fork, fork, fork, (false, false), known, (false, false)];
    for jobs in [
        connected.forge.queued_jobs().await.unwrap(),
        connected.forge.running_jobs().await.unwrap(),
    ] {
        let origins: Vec<_> = jobs.iter().map(|job| (job.is_fork, job.fork_known)).collect();
        assert_eq!(origins, expected);
    }
}

// GitLabClientTests.testProjectJobsReadPastAFullPage
#[tokio::test]
async fn pages_that_move_count_a_job_once() {
    let page = |first: usize, count: usize| {
        let jobs: Vec<_> = (first..first + count).map(|id| job(id, r#""macos""#)).collect();
        (200, format!("[{}]", jobs.join(",")))
    };
    let connected = Connected::new("acme/api", &[], move |request| {
        // The second page begins with the job that the first ended with.
        if request.ends_with("&page=1") {
            page(1, 100)
        } else {
            page(100, 2)
        }
    })
    .await;
    assert_eq!(names(&connected).await.len(), 101);
    assert_eq!(
        connected.requests().await,
        [list(7, "pending", 1), list(7, "pending", 2)]
    );

    let endless = Connected::new("acme/api", &[], move |_| page(1, 100)).await;
    assert_eq!(names(&endless).await.len(), 100);
    assert_eq!(endless.requests().await.len(), 5);
}

// GitLabClientTests.testSingleProjectJobReadFailuresAreNotAnEmptyQueue
#[tokio::test]
async fn a_project_that_cannot_be_read_is_no_empty_queue() {
    let connected = Connected::project(&[("GET /api/v4/projects/7/jobs", 403, "{}")]).await;
    assert!(connected.forge.queued_jobs().await.is_err());
}

// GitLabClientTests.testGroupJobsFanOutOverRecentProjectsAndSkipUnreadableOnes,
// testGroupSkipsAProjectThatErrorsOrReturnsGarbage, testGroupRethrowsWhenEveryProjectFails and
// testGroupRethrowsUnauthorizedEvenWhenOtherProjectsWork
#[tokio::test]
async fn a_group_is_read_project_by_project() {
    let second = Arc::new(AtomicU16::new(200));
    let status = Arc::clone(&second);
    let connected = Connected::new("acme", &[], move |request| match request {
        PROJECTS => (
            200,
            r#"[{"id":1,"path_with_namespace":"acme/a"},{"id":2,"path_with_namespace":"acme/b"}]"#.to_owned(),
        ),
        _ if request.contains("/projects/1/") => (200, format!("[{}]", job(20, r#""macos""#))),
        _ => match status.load(Ordering::Relaxed) {
            200 => (200, format!("[{}]", job(10, r#""macos""#))),
            299 => (200, "<html>".to_owned()),
            refused => (refused, String::new()),
        },
    })
    .await;
    // The oldest job first, whatever its project.
    assert_eq!(names(&connected).await, ["job-10", "job-20"]);
    let mut requests = connected.requests().await;
    requests.sort();
    assert_eq!(
        requests,
        [PROJECTS.to_owned(), list(1, "pending", 1), list(2, "pending", 1)]
    );

    for refused in [403, 404, 299] {
        second.store(refused, Ordering::Relaxed);
        assert_eq!(names(&connected).await, ["job-20"], "{refused}");
        let log = connected.rig.log();
        let warning = log.last().unwrap();
        assert!(warning.contains(" gitlab: skipping jobs of acme/b: "), "{warning}");
    }
    second.store(401, Ordering::Relaxed);
    assert!(connected.forge.queued_jobs().await.is_err());
    // The projects were good all along.
    let lists = connected
        .requests()
        .await
        .into_iter()
        .filter(|request| request == PROJECTS);
    assert_eq!(lists.count(), 1);
}

#[tokio::test]
async fn a_group_none_of_whose_projects_can_be_read_is_an_error() {
    for (projects, status, is_error) in [
        (r#"[{"id":1,"path_with_namespace":"acme/a"}]"#, 200, true),
        ("[]", 200, false),
        ("", 403, true),
    ] {
        let connected = Connected::new("acme", &[], move |request| {
            route(&[(PROJECTS, status, projects)], request)
        })
        .await;
        assert_eq!(connected.forge.queued_jobs().await.is_err(), is_error, "{projects}");
    }
}

// TelemetryForgeOutcomeTests.testGitLabFinishedJobReportsItsVerdictAndTimes, testGitLabUnfinishedJobHasNoVerdictYet
// and testGitLabNeedsAProjectAndAJobID
#[tokio::test]
async fn a_job_that_is_over_has_an_outcome() {
    let connected = Connected::project(&[
        (
            "GET /api/v4/projects/grp%2Fsub%2Fapi/jobs/42",
            200,
            r#"{"status":"failed","failure_reason":"script_failure","started_at":"2026-12-24T12:00:00Z",
                "finished_at":"2026-12-24T12:01:00Z"}"#,
        ),
        (
            "GET /api/v4/projects/grp%2Fsub%2Fapi/jobs/43",
            200,
            r#"{"status":"running","started_at":"2026-12-24T12:00:00Z"}"#,
        ),
    ])
    .await;
    let correlation = |job: Option<&str>, repository: Option<&str>| JobCorrelation {
        job_id: job.map(str::to_owned),
        repository: repository.map(str::to_owned),
        ..JobCorrelation::default()
    };
    let project = Some("grp/sub/api");
    let ended = connected.forge.job_outcome(&correlation(Some("42"), project)).await;
    let ended = ended.unwrap().unwrap();
    assert_eq!(
        ended.result,
        JobResult::from_gitlab(Some("failed"), Some("script_failure"))
    );
    assert_eq!(ended.started_at.unwrap().to_iso8601(), "2026-12-24T12:00:00Z");
    assert_eq!(ended.completed_at.unwrap().to_iso8601(), "2026-12-24T12:01:00Z");
    let running = connected.forge.job_outcome(&correlation(Some("43"), project)).await;
    assert_eq!(running.unwrap().unwrap(), kinhin_domain::JobOutcome::default());
    for (job, repository) in [(None, project), (Some("42"), None), (Some("4/2"), project)] {
        let outcome = connected.forge.job_outcome(&correlation(job, repository)).await;
        assert_eq!(outcome.unwrap(), None);
    }
    assert_eq!(connected.requests().await.len(), 2);
    let missing = connected.forge.job_outcome(&correlation(Some("44"), project)).await;
    let missing = missing.unwrap_err();
    assert!(!matches!(missing, ForgeError::RegistrationFailed { .. }));
    assert!(!missing.to_string().is_empty());
}
