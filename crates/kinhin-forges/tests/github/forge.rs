//! The queue, the running jobs and what the engine asks about them.

use std::collections::BTreeSet;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_domain::{
    Forge as _, ForgeExitSemantics, ForgeId, ForgeRegistration, JobOrigin, JobResult, QueueActionsForge as _,
};

use kinhin_forges::github::GitHubForge;
use wiremock::matchers::method;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::support::{Rig, owned};
use crate::{Connected, MINE, job, job_list, jobs, run, run_list, runs, web};

#[tokio::test]
async fn the_forge_describes_itself() {
    let connected = Connected::repository(&[]).await;
    let forge = &connected.forge;
    assert_eq!((forge.id(), forge.name().as_str()), (ForgeId::GitHub, "github"));
    assert_eq!(forge.scope(), "acme/web");
    assert_eq!(forge.labels(), ["self-hosted", "macOS"]);
    assert_eq!(forge.registration(), ForgeRegistration::SharedShortLived);
    assert_eq!(forge.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert_eq!(forge.registration_url(), format!("{}/acme/web", connected.server.uri()));
    assert!(forge.jit().is_none() && forge.queue_actions().is_some());
    assert!(forge.finished_lookup_costs_requests());
}

// GitHubClientTests, queued jobs in queued and in running runs, their labels, forks and times
#[tokio::test]
async fn the_queue_has_the_fleets_jobs_of_all_active_runs() {
    let connected = Connected::new("acme/web", |request| {
        let body = match request {
            _ if request == runs("queued") => run_list(&[
                run(1, "acme/web", "Acme/Web"),
                r#"{"id":2,"repository":null,"head_branch":null,"head_sha":null}"#.to_owned(),
            ]),
            _ if request == runs("in_progress") => {
                run_list(&[run(1, "acme/web", "acme/web"), run(3, "acme/web", "mallory/web")])
            }
            _ if request == jobs(1) => job_list(&[
                job(10, "queued", MINE, "null"),
                job(11, "in_progress", MINE, "null"),
                job(12, "queued", r#""ubuntu-latest""#, "null"),
            ]),
            _ if request == jobs(2) => job_list(&[
                job(20, "queued", r#""macOS","gpu","self-hosted""#, "null"),
                r#"{"id":21,"run_id":2,"name":"bare","status":"queued"}"#.to_owned(),
            ]),
            _ => job_list(&[job(30, "queued", MINE, "null")]),
        };
        (200, body)
    })
    .await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    let names: Vec<_> = queued.iter().map(|job| job.name.as_str()).collect();
    assert_eq!(names, ["job-10", "job-20", "job-30"]);
    let origins: Vec<_> = queued.iter().map(kinhin_domain::ForgeJob::origin).collect();
    assert_eq!(origins, [JobOrigin::Trusted, JobOrigin::Unknown, JobOrigin::Fork]);
    assert_eq!(queued[1].labels, Some(owned(&["gpu", "macOS", "self-hosted"])));
    assert_eq!(queued[1].repository.as_deref(), Some("acme/web"));
    let first = &queued[0];
    assert_eq!(
        (first.git_ref.as_deref(), first.sha.as_deref()),
        (Some("main"), Some("acb5820ced"))
    );
    let correlation = first.correlation.clone().unwrap();
    assert_eq!(correlation.run_id.as_deref(), Some("29679449"));
    assert_eq!(
        (correlation.run_attempt, correlation.job_id.as_deref()),
        (Some(2), Some("10"))
    );
    assert_eq!(correlation.enqueued_at.unwrap().to_iso8601(), "2026-12-24T12:00:00Z");
    assert_eq!(connected.requests().await.len(), 5, "each run is read once");

    // A pool that takes jobs by its marker alone.
    let other = connected
        .forge
        .relabeled(&owned(&["gpu"]), &owned(&["kinhin-docker"]))
        .unwrap();
    assert_eq!(other.labels(), ["gpu"]);
    assert_eq!(other.queued_jobs().await.unwrap().len(), 1);
}

// GitHubClientTests, running jobs; a queued run with a running job (#237)
#[tokio::test]
async fn running_jobs_name_their_runner() {
    let connected = Connected::new("acme/web", |request| {
        let body = match request {
            _ if request == runs("queued") => run_list(&[run(1, "acme/web", "acme/web")]),
            _ if request == runs("in_progress") => run_list(&[]),
            _ => job_list(&[
                job(10, "in_progress", r#""other""#, r#""kinhin-1""#),
                job(11, "queued", MINE, "null"),
            ]),
        };
        (200, body)
    })
    .await;
    let running = connected.forge.running_jobs().await.unwrap();
    assert_eq!(running.len(), 1);
    assert_eq!(running[0].runner_name.as_deref(), Some("kinhin-1"));
    assert_eq!(running[0].repository.as_deref(), Some("acme/web"));
}

// GitHubClientTests, a matrix with more than one page of jobs, and a job on two pages
#[tokio::test]
async fn all_pages_of_a_runs_jobs_are_read_each_job_once() {
    let page = |ids: std::ops::Range<u32>| {
        let jobs: Vec<_> = ids.map(|id| job(id, "queued", MINE, "null")).collect();
        (200, job_list(&jobs))
    };
    let connected = Connected::new("acme/web", move |request| match request {
        _ if request == runs("queued") => (200, run_list(&[run(1, "acme/web", "acme/web")])),
        _ if request == runs("in_progress") => (200, run_list(&[])),
        _ if request.ends_with("&page=1") => page(0..100),
        _ => page(98..110),
    })
    .await;
    assert_eq!(connected.forge.queued_jobs().await.unwrap().len(), 110);
    assert_eq!(connected.requests().await.len(), 4);

    let endless = Connected::new("acme/web", move |request| match request {
        _ if request == runs("queued") => (200, run_list(&[run(1, "acme/web", "acme/web")])),
        _ if request == runs("in_progress") => (200, run_list(&[])),
        _ => page(0..100),
    })
    .await;
    assert_eq!(endless.forge.queued_jobs().await.unwrap().len(), 100);
    assert_eq!(endless.requests().await.len(), 12);
}

fn listed(names: &[&str]) -> String {
    let repositories: Vec<_> = names
        .iter()
        .map(|name| format!(r#"{{"full_name":"{name}"}}"#))
        .collect();
    format!("[{}]", repositories.join(","))
}

// GitHubClientTests.testOrgScope…: the runs of an organization come from its repositories
#[tokio::test]
async fn an_organizations_queue_is_read_from_its_repositories() {
    let connected = Connected::new("acme", |request| {
        let body = match request {
            "GET /api/v3/orgs/acme/repos?sort=pushed&direction=desc&per_page=100&page=1" => {
                listed(&["acme/api", "acme/secret", "acme/../../user", "acme/web"])
            }
            _ if request.contains("/acme/secret/") => return (404, String::new()),
            _ if request.contains("status=in_progress") => run_list(&[]),
            _ if request.contains("/acme/api/actions/runs?") => run_list(&[run(1, "acme/api", "acme/api")]),
            _ if request.contains("/acme/web/actions/runs?") => run_list(&[run(2, "acme/web", "acme/web")]),
            _ if request.contains("/runs/1/") => job_list(&[job(10, "queued", MINE, "null")]),
            _ => job_list(&[job(20, "queued", MINE, "null")]),
        };
        (200, body)
    })
    .await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    let repositories: Vec<_> = queued.iter().map(|job| job.repository.as_deref().unwrap()).collect();
    assert_eq!(repositories, ["acme/api", "acme/web"]);
    connected.forge.queued_jobs().await.unwrap();
    let lists = |requests: &[String]| requests.iter().filter(|line| line.contains("/repos?")).count();
    let requests = connected.requests().await;
    assert_eq!((requests.len(), lists(&requests)), (1 + 2 * 8, 1));
    assert!(!requests.iter().any(|line| line.contains("/orgs/acme/actions/runs")));
}

// GitHubClientTests, an organization whose repositories the token cannot list
#[tokio::test]
async fn an_organization_that_lists_nothing_is_read_from_the_tokens_own_list() {
    let connected = Connected::new("acme", |request| match request {
        _ if request.starts_with("GET /api/v3/orgs/") => (404, String::new()),
        _ if request.starts_with("GET /api/v3/user/repos?") => (200, listed(&["me/dotfiles", "acme/web"])),
        _ => (200, run_list(&[])),
    })
    .await;
    assert_eq!(connected.forge.running_jobs().await.unwrap(), []);
    assert_eq!(
        connected.requests().await[1],
        "GET /api/v3/user/repos?affiliation=owner,collaborator,organization_member&sort=pushed&direction=desc\
         &per_page=100&page=1"
    );
    let failing = Connected::new("acme", |request| {
        let is_own_list = request.starts_with("GET /api/v3/user/");
        (if is_own_list { 401 } else { 404 }, String::new())
    })
    .await;
    let error = failing.forge.running_jobs().await.unwrap_err();
    assert!(error.to_string().starts_with("GitHub rejected the token"), "{error}");
}

// GitHubClientTests, the bound on repositories, and one that fails
#[tokio::test]
async fn the_twenty_repositories_with_the_latest_changes_are_read() {
    let connected = Connected::new("acme", |request| {
        if request.contains("/orgs/") {
            let names: Vec<_> = (0..30).map(|number| format!("acme/r{number}")).collect();
            let names: Vec<_> = names.iter().map(String::as_str).collect();
            return (200, listed(&names));
        }
        (if request.contains("/acme/r19/") { 422 } else { 200 }, run_list(&[]))
    })
    .await;
    let error = connected.forge.queued_jobs().await.unwrap_err();
    assert!(error.to_string().starts_with("GitHub HTTP 422"), "{error}");
    assert!(
        !connected
            .requests()
            .await
            .iter()
            .any(|line| line.contains("/acme/r20/"))
    );
}

// GitHubRunSharingTests: `busy`, the last changed, has more queued runs than one poll reads
#[tokio::test]
async fn a_busy_repository_leaves_room_for_the_others() {
    let connected = Connected::new("acme", |request| {
        let queued = |ids: std::ops::RangeInclusive<u32>, name: &str| {
            let runs: Vec<_> = ids.map(|id| run(id, name, name)).collect();
            run_list(&runs)
        };
        let body = match request {
            _ if request.contains("/repos?") => listed(&["acme/busy", "acme/small", "acme/other"]),
            _ if request.contains("status=in_progress") => run_list(&[]),
            _ if request.contains("/acme/busy/actions/runs?") => queued(1..=65, "acme/busy"),
            _ if request.contains("/acme/small/actions/runs?") => queued(101..=102, "acme/small"),
            _ if request.contains("/acme/other/actions/runs?") => queued(201..=201, "acme/other"),
            _ => {
                let id = request.split('/').rev().nth(1).unwrap().parse().unwrap();
                job_list(&[job(id, "queued", MINE, "null")])
            }
        };
        (200, body)
    })
    .await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    let names: Vec<_> = queued.iter().map(|job| job.name.clone()).collect();
    let expected: Vec<_> = (1..=47).chain([101, 102, 201]).map(|id| format!("job-{id}")).collect();
    assert_eq!(names, expected);
    let requests = connected.requests().await;
    assert_eq!(requests.iter().filter(|request| request.contains("/jobs?")).count(), 50);
}

// GitHubClientTests, runnersFinished
#[tokio::test]
async fn a_runner_that_came_and_went_is_found_in_the_finished_jobs() {
    let answer = |request: &str| {
        let body = match request {
            _ if request == runs("in_progress") => run_list(&[run(1, "acme/web", "acme/web")]),
            _ if request == web("/actions/runs?status=completed&per_page=20&page=1") => {
                let many: Vec<_> = (2..60).map(|id| run(id, "acme/web", "acme/web")).collect();
                run_list(&many)
            }
            _ if request == jobs(1) => job_list(&[
                job(10, "completed", MINE, r#""kinhin-1""#),
                job(11, "in_progress", MINE, r#""kinhin-2""#),
                job(12, "completed", MINE, "null"),
            ]),
            _ => job_list(&[job(20, "completed", MINE, r#""other""#)]),
        };
        (200, body)
    };
    let connected = Connected::new("acme/web", answer).await;
    let finished = |names: &'static [&'static str]| {
        let forge = connected.forge.clone();
        async move { forge.runners_reported_finished(&owned(names)).await }
    };
    assert_eq!(finished(&[]).await, BTreeSet::new());
    assert_eq!(connected.requests().await.len(), 0);
    let found = BTreeSet::from(["kinhin-1".to_owned()]);
    assert_eq!(finished(&["kinhin-1"]).await, found);
    assert_eq!(connected.requests().await.len(), 3, "it stops at the last name");
    assert_eq!(finished(&["kinhin-1", "kinhin-2"]).await, found);
    assert_eq!(connected.requests().await.len(), 3 + 22, "it stops after twenty runs");

    let failing = Connected::repository(&[]).await;
    assert_eq!(
        failing.forge.runners_reported_finished(&owned(&["a"])).await,
        BTreeSet::new()
    );
    let log = failing.rig.log();
    assert!(
        log[0].starts_with("debug github: could not read the finished jobs: "),
        "{log:?}"
    );
}

// GitHubRunnersFinishedTests.testAnOrganizationIsSearchedInItsNewestRuns
#[tokio::test]
async fn a_finished_runner_is_looked_for_in_the_newest_runs_of_all_repositories() {
    let connected = Connected::new("acme", |request| {
        let body = match request {
            _ if request.contains("/repos?") => listed(&["acme/api", "acme/web"]),
            _ if request.contains("status=completed") => {
                let (first, name, day) = if request.contains("/acme/web/") {
                    (100, "acme/web", 24)
                } else {
                    (1, "acme/api", 23)
                };
                let updated = format!(r#"{{"updated_at":"2026-12-{day}T12:00:00Z","#);
                let ended = |id| run(id, name, name).replacen('{', &updated, 1);
                run_list(&(first..first + 20).map(ended).collect::<Vec<_>>())
            }
            _ if request.contains("/runs?") => run_list(&[]),
            _ => job_list(&[]),
        };
        (200, body)
    })
    .await;
    let finished = connected.forge.runners_reported_finished(&owned(&["a"])).await;
    assert_eq!(finished, BTreeSet::new());
    let requests = connected.requests().await;
    let jobs: Vec<_> = requests.iter().filter(|request| request.contains("/jobs?")).collect();
    assert_eq!(jobs.len(), 20);
    assert!(jobs.iter().all(|request| request.contains("/acme/web/")), "{jobs:?}");
}

// GitHubRunnersFinishedTests.testALowBudgetIsNotSpentOnTheSearch
#[tokio::test]
async fn a_low_budget_is_not_spent_on_finished_runners() {
    let answer = ResponseTemplate::new(200)
        .insert_header("x-ratelimit-limit", "5000")
        .insert_header("x-ratelimit-remaining", "400")
        // A minute after the clock's start.
        .insert_header("x-ratelimit-reset", "1798115505")
        .set_body_string(run_list(&[]));
    let server = MockServer::start().await;
    Mock::given(method("GET")).respond_with(answer).mount(&server).await;
    let rig = Rig::new();
    let forge = GitHubForge::new(rig.client("acme/web", &server.uri()), crate::settings());
    let names = owned(&["a"]);
    // Only the first answer tells that the budget is low.
    for (passed, requests) in [(0, 2), (0, 2), (60, 4)] {
        rig.clock.advance(Duration::from_secs(passed));
        assert_eq!(forge.runners_reported_finished(&names).await, BTreeSet::new());
        assert_eq!(server.received_requests().await.unwrap().len(), requests, "{passed}");
    }
}

// GitHubClientTests, jobOutcome
#[tokio::test]
async fn the_outcome_of_a_job_has_its_steps() {
    let connected = Connected::new("acme/web", |request| {
        let done = job(10, "completed", MINE, "null")
            .replacen(r#""conclusion":null"#, r#""conclusion":"timed_out""#, 1)
            .replace(r#""completed_at":null"#, r#""completed_at":"2026-12-24T12:01:00Z""#);
        let running = job(11, "in_progress", MINE, "null");
        (200, if request.ends_with("/10") { done } else { running })
    })
    .await;
    let forge = &connected.forge;
    let correlation = |id: &str, repository: Option<&str>| kinhin_domain::JobCorrelation {
        job_id: Some(id.to_owned()),
        repository: repository.map(str::to_owned),
        ..kinhin_domain::JobCorrelation::default()
    };
    let outcome = forge.job_outcome(&correlation("10", None)).await.unwrap().unwrap();
    assert_eq!(outcome.result, Some(JobResult::Timeout));
    assert_eq!(outcome.completed_at.unwrap().to_iso8601(), "2026-12-24T12:01:00Z");
    let steps: Vec<_> = outcome.steps.iter().map(|step| step.name.as_str()).collect();
    assert_eq!(steps, ["First", "Second"]);
    let running = forge.job_outcome(&correlation("11", Some("acme/api"))).await.unwrap();
    assert_eq!(running, Some(kinhin_domain::JobOutcome::default()));
    assert_eq!(
        connected.requests().await,
        [
            web("/actions/jobs/10"),
            "GET /api/v3/repos/acme/api/actions/jobs/11".to_owned()
        ]
    );
    for (id, repository) in [("x", None), ("1", Some("acme/../x"))] {
        assert_eq!(forge.job_outcome(&correlation(id, repository)).await.unwrap(), None);
    }
    let organization = Connected::new("acme", |_| (500, String::new())).await;
    assert_eq!(
        organization.forge.job_outcome(&correlation("1", None)).await.unwrap(),
        None
    );
}

/// An organization with one repository, and with a run that waits and one that runs. Every request after the first
/// `good` ones is refused.
async fn failing_after(good: usize) -> Connected {
    let count = AtomicUsize::new(0);
    Connected::new("acme", move |request| {
        if count.fetch_add(1, Ordering::Relaxed) >= good {
            return (422, "no".to_owned());
        }
        let body = match request {
            _ if request.starts_with("POST") => "{}".to_owned(),
            _ if request.contains("/repos?") => listed(&["acme/web"]),
            _ if request.contains("/runs?") => run_list(&[run(1, "acme/web", "acme/web")]),
            _ if request.contains("/jobs?") => job_list(&[job(10, "queued", MINE, "null")]),
            _ => r#"{"status":"completed"}"#.to_owned(),
        };
        (200, body)
    })
    .await
}

// No failure is lost on its way, whichever request it is. An empty queue would look like nothing to do.
#[tokio::test]
async fn every_request_that_fails_fails_the_question() {
    let correlation = kinhin_domain::JobCorrelation {
        job_id: Some("1".to_owned()),
        repository: Some("acme/web".to_owned()),
        ..kinhin_domain::JobCorrelation::default()
    };
    // The names of the repositories, two lists of runs and the jobs of the run.
    for good in 0..4 {
        let connected = failing_after(good).await;
        let forge = &connected.forge;
        forge.queued_jobs().await.unwrap_err();
        let connected = failing_after(good).await;
        connected.forge.running_jobs().await.unwrap_err();
        let connected = failing_after(good).await;
        connected.forge.pipeline_detail("a", None).await.unwrap_err();
    }
    // The same, the queue and the jobs again, and then cancel, look and rerun.
    for good in 0..9 {
        let connected = failing_after(good).await;
        connected.forge.requeue_queued_jobs().await.unwrap_err();
    }
    failing_after(9).await.forge.requeue_queued_jobs().await.unwrap();
    for good in 0..4 {
        let connected = failing_after(good).await;
        let finished = connected.forge.runners_reported_finished(&owned(&["a"])).await;
        assert_eq!(finished, BTreeSet::new());
        assert_eq!(connected.rig.log().len(), 1, "{good}");
    }
    let connected = failing_after(0).await;
    connected.forge.runners().await.unwrap_err();
    connected.forge.delete_runner("1").await.unwrap_err();
    connected.forge.job_outcome(&correlation).await.unwrap_err();
    connected.forge.project_file("acme/web", None).await.unwrap_err();
}
