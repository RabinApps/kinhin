//! Which runners count as busy, although the server's word is only as fresh as the runner's last report.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_domain::Forge as _;
use kinhin_forges::gitea::GiteaServer;

use crate::{Connected, Route, actions, route};

const RUNNERS: &str = "GET /api/v1/repos/acme/web/actions/runners";
const JOBS: &str = "GET /api/v1/repos/acme/web/actions/jobs";
const JOBS_1: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=in_progress&page=1&limit=50";
const TASKS: &str = "GET /api/v1/repos/acme/web/actions/tasks";
/// Two runners that read idle and one that is offline.
const IDLE: Route = (
    RUNNERS,
    200,
    r#"[{"id":1,"name":"a","status":"online"},{"id":2,"name":"b","status":"online"},
        {"id":3,"name":"c","status":"offline"}]"#,
);

async fn busy(connected: &Connected) -> Vec<String> {
    let runners = connected.forge.runners().await.unwrap();
    assert!(runners.iter().all(|runner| runner.online));
    let busy = runners.into_iter().filter(|runner| runner.busy);
    busy.map(|runner| runner.id).collect()
}

// GiteaOrgBusyTests.testTheRunnerOfAJobInProgressIsBusy, testWithNoJobInProgressTheRunnerIsIdle;
// ForgeTests.testGiteaRunnerThatReadsIdleIsBusyWhileATaskRuns
#[tokio::test]
async fn the_jobs_in_progress_say_who_is_busy() {
    let cases: &[(&'static [Route], &[&str])] = &[
        (
            &[
                IDLE,
                (
                    JOBS_1,
                    200,
                    r#"{"total_count":3,"jobs":[{"runner_name":"a","status":"in_progress"},
                        {"runner_name":"b","status":"queued"},{"status":"in_progress"}]}"#,
                ),
            ],
            &["1"][..],
        ),
        (
            &[IDLE, (JOBS_1, 200, r#"{"total_count":1,"jobs":[{"runner_name":"b"}]}"#)],
            &["2"],
        ),
        (&[IDLE, (JOBS_1, 200, r#"{"total_count":0,"jobs":null}"#)], &[]),
    ];
    for &(table, expected) in cases {
        let connected = Connected::repository(table).await;
        assert_eq!(busy(&connected).await, expected);
        assert_eq!(connected.requests().await.len(), 2);
    }
}

// ForgeTests.testGiteaRunnerIsBusyWhenTheBusyFlagIsSetEvenThoughStatusIsOnline
#[tokio::test]
async fn nothing_more_is_asked_when_no_runner_reads_idle() {
    let connected = Connected::repository(&[(
        RUNNERS,
        200,
        r#"[{"id":1,"name":"a","status":"online","busy":true},{"id":2,"name":"b","status":"offline"}]"#,
    )])
    .await;
    assert_eq!(busy(&connected).await, ["1"]);
    assert_eq!(connected.requests().await, [actions("/runners?page=1&limit=50")]);
}

// ForgeTests.testGiteaRunnerThatReadsIdleIsBusyWhileATaskRuns, on a server without a job list
#[tokio::test]
async fn in_a_repository_a_task_without_a_runner_makes_all_online_ones_busy() {
    let one_task = (TASKS, 200, r#"{"workflow_runs":[{"id":1,"status":"running"}]}"#);
    let no_task = (TASKS, 200, r#"{"workflow_runs":[]}"#);
    let one_busy = (
        RUNNERS,
        200,
        r#"[{"id":1,"name":"a","busy":true},{"id":2,"name":"b","status":"online"}]"#,
    );
    for (table, expected) in [
        ([IDLE, one_task], &["1", "2"][..]),
        ([IDLE, no_task], &[]),
        ([one_busy, one_task], &["1"]),
        ([one_busy, (TASKS, 403, "")], &["1"]),
    ] {
        let answer = move |request: &str| route(&table, request);
        let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.24.0", answer).await;
        assert_eq!(busy(&connected).await, expected);
        // The missing job list is not asked for again.
        assert_eq!(busy(&connected).await, expected);
        let jobs = connected
            .requests()
            .await
            .iter()
            .filter(|line| line.contains("/jobs?"))
            .count();
        assert_eq!(jobs, 1);
    }
}

#[tokio::test]
async fn too_many_jobs_or_a_failing_list_leave_it_to_the_tasks() {
    let page = |jobs: &str| format!(r#"{{"total_count":9000,"jobs":[{jobs}]}}"#);
    let job = r#"{"runner_name":"a","status":"in_progress"}"#;
    for (status, body, asked, is_logged) in [
        (200, page(job), 20, false),
        (200, page(""), 1, false),
        (200, r#"{"jobs":[]}"#.to_owned(), 1, true),
        (500, String::new(), 3, true),
    ] {
        let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", move |request| {
            if request.starts_with(JOBS) {
                return (status, body.clone());
            }
            route(
                &[IDLE, (TASKS, 200, r#"{"workflow_runs":[{"id":1,"status":"running"}]}"#)],
                request,
            )
        })
        .await;
        assert_eq!(busy(&connected).await, ["1", "2"]);
        let jobs = connected
            .requests()
            .await
            .iter()
            .filter(|line| line.starts_with(JOBS))
            .count();
        assert_eq!(jobs, asked);
        let log = connected.rig.log();
        let line = "debug gitea: could not read the jobs in progress: ";
        assert_eq!(log.iter().any(|entry| entry.starts_with(line)), is_logged, "{log:?}");
    }
}

/// The status of an answer, and the states of the runners in it.
type Reading = (u16, &'static str);

/// An organization on Forgejo whose runner list changes with each reading; the last one repeats.
async fn organization(readings: &'static [Reading]) -> Connected {
    let read = AtomicUsize::new(0);
    Connected::new(GiteaServer::Forgejo, "acme", "15.0.0+gitea-1.22.0", move |request| {
        assert!(
            request.starts_with("GET /api/v1/orgs/acme/actions/runners?"),
            "{request}"
        );
        let next = read.fetch_add(1, Ordering::Relaxed).min(readings.len() - 1);
        let (status, statuses) = readings[next];
        let runner = |(id, status)| format!(r#"{{"id":{id},"name":"r{id}","status":"{status}"}}"#);
        let runners: Vec<_> = statuses.split(' ').enumerate().map(runner).collect();
        (status, format!("[{}]", runners.join(",")))
    })
    .await
}

// GiteaOrgBusyTests.testAnIdleReadingIsConfirmedByASecondOne
#[tokio::test]
async fn in_an_organization_an_idle_reading_is_confirmed_by_a_second_one() {
    let cases: &[(&'static [Reading], &[&str])] = &[
        (
            &[(200, "idle active offline"), (200, "active idle offline")],
            &["0", "1"][..],
        ),
        (&[(200, "idle idle"), (200, "idle idle")], &[]),
        // Nobody is called idle on one reading.
        (&[(200, "idle idle offline"), (403, "idle")], &["0", "1"]),
    ];
    for &(readings, expected) in cases {
        let connected = organization(readings).await;
        assert_eq!(busy(&connected).await, expected);
        assert_eq!(connected.requests().await.len(), 2);
        assert_eq!(connected.rig.pauses(), [Duration::from_secs(1)]);
        let failed = readings[1].0 == 403;
        let log = connected.rig.log();
        assert_eq!(
            log.iter()
                .any(|line| line.contains("could not list the runners again: ")),
            failed,
            "{log:?}"
        );
    }
}

// GiteaOrgBusyTests.testWithNoJobListARunnerSeenBusyIsHeldForAWhile
#[tokio::test]
async fn in_an_organization_a_busy_runner_is_held_for_a_while() {
    let connected = organization(&[(200, "active"), (200, "idle")]).await;
    assert_eq!(busy(&connected).await, ["0"]);
    assert_eq!(busy(&connected).await, ["0"], "it was busy a moment ago");
    assert_eq!(connected.requests().await.len(), 2);
    connected.rig.clock.advance(Duration::from_secs(15));
    assert_eq!(busy(&connected).await, [""; 0]);
    assert_eq!(connected.requests().await.len(), 4);
}
