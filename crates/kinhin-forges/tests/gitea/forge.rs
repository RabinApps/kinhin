//! What the engine sees of a Gitea or Forgejo account: queue, tasks, runners.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{
    Forge as _, ForgeExitSemantics, ForgeId, ForgeJob, ForgeRegistration, ForgeRunner, JobCorrelation, Timestamp,
};
use kinhin_forges::gitea::{GiteaForge, GiteaServer};

use crate::{Connected, Rig, Route, TOKEN, TOKEN_PATH, VERSION_PATH, owned, requests, route, routes, settings};

/// Forgejo's queue for the labels of [`settings`].
const FORGEJO_QUEUE: &str = "GET /api/v1/repos/acme/web/actions/runners/jobs?labels=macos,linux,kinhin-container,\
                             kinhin-docker,kinhin-host";
const QUEUE: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=queued&page=1&limit=50";
const WAITING: &str = "GET /api/v1/repos/acme/web/actions/tasks?status=waiting&page=1&limit=50";
const RUNNING: &str = "GET /api/v1/repos/acme/web/actions/tasks?status=running&page=1&limit=50";
/// What Gitea has from 1.25, and Forgejo not.
const IN_PROGRESS: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=in_progress&page=1&limit=50";
const RUNNERS: &str = "GET /api/v1/repos/acme/web/actions/runners?page=1&limit=50";
const RUNNERS_MISSING: Route = ("GET /api/v1/repos/acme/web/actions/runners", 404, "");
const NO_TASKS: &str = r#"{"total_count":0,"workflow_runs":[]}"#;

async fn forgejo(table: &'static [Route]) -> Connected {
    Connected::new(
        GiteaServer::Forgejo,
        "acme/web",
        "11.0.3+gitea-1.22.0",
        move |request| route(table, request),
    )
    .await
}

/// `count` entries, the numbers from `first` up in place of `#`.
fn entries(count: usize, first: usize, entry: &str) -> String {
    let entries: Vec<_> = (first..first + count)
        .map(|n| entry.replace('#', &n.to_string()))
        .collect();
    entries.join(",")
}

/// The page number in a request.
fn page(request: &str) -> usize {
    let (_, rest) = request.split_once("page=").unwrap();
    rest.split('&').next().unwrap().parse().unwrap()
}

// ForgejoConfigTests.testForgejoIdentityAndDemand, the identity
#[tokio::test]
async fn a_forge_says_what_it_is() {
    for (server, id) in [
        (GiteaServer::Gitea, ForgeId::Gitea),
        (GiteaServer::Forgejo, ForgeId::Forgejo),
    ] {
        let connected = Connected::new(server, "acme/web", "1.25.5", |_| (404, String::new())).await;
        let forge = &connected.forge;
        assert_eq!((forge.id(), forge.name()), (id, id.as_str().to_owned()));
        assert_eq!(forge.account().as_str(), "work");
        assert_eq!(forge.scope(), "acme/web");
        assert_eq!(forge.credentials().token.expose(), TOKEN);
        assert_eq!(forge.labels(), ["macos:host"]);
        assert_eq!(forge.registration(), ForgeRegistration::SharedLongLived);
        assert_eq!(forge.exit_semantics(), ForgeExitSemantics::IdleGrace);
        assert!(forge.removes_one_job_runners() && forge.one_job_depends_on_release());
        assert_eq!(forge.registration_url(), connected.server.uri());
        assert_eq!(forge.mint_registration_token().await.unwrap().expose(), "registration");
        assert!(forge.rate_limit().is_none());
        assert_eq!(connected.requests().await, [""; 0]);
    }
}

#[tokio::test]
async fn a_forge_needs_a_registration_token_but_not_the_release() {
    let rig = Rig::new();
    let refusing = routes(&[(TOKEN_PATH, 401, "")]).await;
    let error = GiteaForge::connect(rig.client(&refusing.uri()), settings(0))
        .await
        .err()
        .unwrap();
    assert!(error.to_string().contains("401"), "{error}");
    assert_eq!(requests(&refusing).await, [TOKEN_PATH]);

    let silent = routes(&[(TOKEN_PATH, 200, r#"{"token":"t"}"#)]).await;
    let forge = GiteaForge::connect(rig.client(&silent.uri()), settings(0))
        .await
        .unwrap();
    assert_eq!(forge.runners_limited_to_one_job(), None);
    let log = rig.log();
    assert!(
        log[0].starts_with("debug gitea: could not read the server version: Gitea returned 404"),
        "{log:?}"
    );
}

// OneJobRunnerTests, the recheck
#[tokio::test]
async fn the_release_is_read_again_when_it_does_not_limit_runners() {
    let old = |request: &str| route(&[(QUEUE, 200, r#"{"jobs":[{"name":"a"}]}"#)], request);
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.23.0", old).await;
    let Connected { rig, forge, .. } = &connected;
    assert_eq!(forge.runners_limited_to_one_job(), Some(false));
    rig.clock.advance(Duration::from_secs(599));
    forge.queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await, [QUEUE]);
    rig.clock.advance(Duration::from_secs(1));
    forge.queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await, [QUEUE, VERSION_PATH, QUEUE]);

    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.24.0", old).await;
    assert_eq!(connected.forge.runners_limited_to_one_job(), Some(true));
    connected.forge.mark_runners_not_limited_to_one_job();
    assert_eq!(connected.forge.runners_limited_to_one_job(), Some(false));
    connected.forge.read_one_job_support().await;
    assert_eq!(connected.forge.runners_limited_to_one_job(), Some(true));
    // Another server may have taken its place.
    connected.rig.clock.advance(Duration::from_mins(10));
    connected.forge.queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await, [VERSION_PATH, VERSION_PATH, QUEUE]);
}

/// A server that is down for a moment costs no runner that waits, and gets none registered.
#[tokio::test]
async fn a_known_release_stays_until_a_runner_relies_on_it() {
    let rig = Rig::new();
    let server = routes(&[
        (TOKEN_PATH, 200, r#"{"token":"t"}"#),
        (VERSION_PATH, 200, r#"{"version":"1.24.0"}"#),
        (QUEUE, 200, r#"{"jobs":[{"name":"a"}]}"#),
    ])
    .await;
    let forge = GiteaForge::connect(rig.client(&server.uri()), settings(0))
        .await
        .unwrap();
    server.reset().await;
    rig.clock.advance(Duration::from_mins(10));
    assert!(forge.queued_jobs().await.is_err());
    assert_eq!(forge.runners_limited_to_one_job(), Some(true));
    forge.read_one_job_support().await;
    assert_eq!(forge.runners_limited_to_one_job(), None);
}

// ForgeTests.testGiteaQueuedJobsUseTheJobsEndpointWhenTheServerHasIt, testGitea126QueuedJobShapeCarriesRepositoryRefAndSha
#[tokio::test]
async fn gitea_lists_its_queued_jobs() {
    let connected = Connected::repository(&[(
        QUEUE,
        200,
        r#"{"total_count":4,"jobs":[
            {"id":1,"name":"build","status":"queued","labels":["macos"],"head_branch":"main","head_sha":"abc",
             "url":"https://g/api/v1/repos/acme/api/actions/jobs/1"},
            {"name":"test","repository":{"full_name":"acme/site"},"ref":"refs/heads/x","head_branch":"y","sha":"1",
             "head_sha":"2","runs_on":["linux"]},
            {"id":"odd","name":"lint","repository":"acme/lib"},
            {"repository":{"id":4}}]}"#,
    )])
    .await;
    let job = |name: &str, repository: &str| ForgeJob {
        repository: Some(repository.to_owned()),
        ..ForgeJob::new(name)
    };
    assert_eq!(
        connected.forge.queued_jobs().await.unwrap(),
        [
            ForgeJob {
                labels: Some(owned(&["macos"])),
                git_ref: Some("main".to_owned()),
                sha: Some("abc".to_owned()),
                correlation: Some(JobCorrelation {
                    job_id: Some("1".to_owned()),
                    ..JobCorrelation::default()
                }),
                ..job("build", "acme/api")
            },
            ForgeJob {
                labels: Some(owned(&["linux"])),
                git_ref: Some("refs/heads/x".to_owned()),
                sha: Some("1".to_owned()),
                ..job("test", "acme/site")
            },
            job("lint", "acme/lib"),
            job("job", "acme/web"),
        ]
    );
    assert_eq!(connected.requests().await, [QUEUE]);
}

/// Gitea lists every waiting job. A runner for one that it cannot take would stand idle and go, again and again.
#[tokio::test]
async fn a_job_that_no_runner_fits_is_no_demand() {
    // The tasks would name the same jobs, without their labels.
    let connected = Connected::with_floor(GiteaServer::Gitea, "acme/web", "1.26.4", 1, |request| {
        let jobs = r#"{"total_count":3,"jobs":[{"id":1,"labels":["linux","gpu"]},{"id":2,"labels":["Linux"]},
            {"id":3,"labels":["macos"]}]}"#;
        route(&[(QUEUE, 200, jobs), (WAITING, 200, r#"{"total_count":3}"#)], request)
    })
    .await;
    for (served, expected) in [(&["linux:host"][..], 0), (&["linux", "gpu"], 1), (&[], 1)] {
        let forge = connected.forge.relabeled(&[], &owned(served)).unwrap();
        assert_eq!(forge.queued_jobs().await.unwrap().len(), expected, "{served:?}");
    }
    assert_eq!(connected.requests().await, [QUEUE; 3]);
}

/// The fleet says why it cannot run such a job, so it has to hear of it.
#[tokio::test]
async fn a_job_with_a_size_that_is_not_served_is_still_listed() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.26.4", |request| {
        let jobs = r#"{"total_count":4,"jobs":[{"id":1,"labels":["linux","kinhin-cpu-64"]},
            {"id":2,"labels":["linux","kinhin-memory-2"]},{"id":3,"labels":["gpu","kinhin-cpu-1"]},
            {"id":4,"labels":["linux","kinhin-cpu-1"]}]}"#;
        route(&[(QUEUE, 200, jobs), (WAITING, 200, r#"{"total_count":0}"#)], request)
    })
    .await;
    for (served, expected) in [
        (&["linux"][..], &[][..]),
        (&["linux", "kinhin-cpu-1"], &["1", "2", "4"]),
    ] {
        let forge = connected.forge.relabeled(&[], &owned(served)).unwrap();
        let jobs = forge.queued_jobs().await.unwrap().into_iter();
        let ids: Vec<_> = jobs.map(|job| job.correlation.unwrap().job_id.unwrap()).collect();
        assert_eq!(ids, expected, "{served:?}");
    }
}

/// A page of waiting jobs: `others` for another runner, then `own`, numbered from `first`.
fn waiting_page(total: &str, others: usize, own: usize, first: usize) -> (u16, String) {
    let others_of = entries(others, first, r#"{"id":#,"labels":["gpu"]}"#);
    let own_of = entries(own, first + others, r#"{"id":#,"labels":["linux"]}"#);
    let jobs = [others_of, own_of].into_iter().filter(|jobs| !jobs.is_empty());
    let jobs = jobs.collect::<Vec<_>>().join(",");
    (200, format!(r#"{{{total}"jobs":[{jobs}]}}"#))
}

#[tokio::test]
async fn jobs_for_other_runners_do_not_hide_the_ones_that_fit() {
    type Answer = fn(usize) -> (u16, String);
    let cases: [(Answer, usize, usize); 4] = [
        // The second page starts with the last job of the first, as after one has started.
        (
            |page| match page {
                1 => waiting_page(r#""total_count":52,"#, 49, 1, 1),
                _ => waiting_page(r#""total_count":52,"#, 0, 2, 50),
            },
            2,
            2,
        ),
        // Without a total a short page is the last.
        (
            |page| match page {
                1 => waiting_page("", 50, 0, 1),
                _ => waiting_page("", 0, 1, 51),
            },
            1,
            2,
        ),
        (|_| waiting_page(r#""total_count":900,"#, 0, 50, 1), 50, 1),
        // What was read before a failure is still true.
        (
            |page| match page {
                1 => waiting_page(r#""total_count":90,"#, 49, 1, 1),
                _ => (403, String::new()),
            },
            1,
            2,
        ),
    ];
    for (index, (answer, jobs, requests)) in cases.into_iter().enumerate() {
        let answer = move |request: &str| answer(page(request));
        let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.26.4", answer).await;
        assert_eq!(connected.forge.queued_jobs().await.unwrap().len(), jobs, "case {index}");
        assert_eq!(connected.requests().await.len(), requests, "case {index}");
    }
}

// ForgeTests.testForgejoQueuedJobsUseTheRunnerJobsEndpointByForgeNotHostname,
// testForgejoJobsOfARepoScopedAccountBelongToItsRepository, testForgejoDemandAsksAboutThePoolLabels
#[tokio::test]
async fn forgejo_lists_the_waiting_jobs_that_fit_the_labels() {
    let connected = forgejo(&[(
        FORGEJO_QUEUE,
        200,
        r#"[{"id":1,"name":"build","runs_on":["linux"],"status":"waiting"},{"name":"b","status":"running"},
            {"name":"c"}]"#,
    )])
    .await;
    let jobs = connected.forge.queued_jobs().await.unwrap();
    let names: Vec<_> = jobs
        .iter()
        .map(|job| (job.name.as_str(), job.repository.as_deref()))
        .collect();
    assert_eq!(names, [("build", Some("acme/web")), ("c", Some("acme/web"))]);
    let id = |job: &ForgeJob| job.correlation.as_ref().and_then(|it| it.job_id.clone());
    assert_eq!(jobs.iter().map(id).collect::<Vec<_>>(), [Some("1".to_owned()), None]);
    assert_eq!(connected.requests().await, [FORGEJO_QUEUE]);
}

// HostileForgeInputTests.testForgejoLabelsCannotAddQueryParameters; ForgeRelabelTests.testGiteaFiltersByTheServedLabels
#[tokio::test]
async fn a_reload_changes_the_labels_and_no_label_adds_a_parameter() {
    let connected = Connected::new(GiteaServer::Forgejo, "acme", "15.0.0+gitea-1.22.0", |_| {
        (200, r#"[{"name":"a"}]"#.to_owned())
    })
    .await;
    let forge = connected.forge.relabeled(&[], &owned(&["a&limit=1", "b c#"])).unwrap();
    let jobs = forge.queued_jobs().await.unwrap();
    assert_eq!(jobs[0].repository, None, "an organization has many");
    assert_eq!(
        connected.requests().await,
        [
            "GET /api/v1/orgs/acme/actions/runners/jobs?labels=macos,a%26limit%3D1,b%20c%23,kinhin-container,kinhin-docker,\
          kinhin-host"
        ]
    );
    assert_eq!(forge.runners_limited_to_one_job(), Some(true));
    forge.mark_runners_not_limited_to_one_job();
    assert_eq!(
        connected.forge.runners_limited_to_one_job(),
        Some(false),
        "both know what the server can do"
    );
}

// ForgeTests.testForgejoQueuedJobsTreatNullAsNothingWaiting, testGiteaQueuedJobsFallBackToTheTaskQueueOnAnOlderServer,
// testGiteaQueuedJobsCarryRepoAttribution
#[tokio::test]
async fn without_a_queue_the_waiting_tasks_are_the_demand() {
    const TASKS: &str = r#"{"total_count":2,"workflow_runs":[
        {"id":7,"name":"build","status":"waiting","repository":{"full_name":"acme/web"},"head_branch":"main",
         "head_sha":"abc","run_number":3,"created_at":"2026-12-24T12:00:00Z"},
        {"id":8,"status":"running"},{"status":"waiting"}]}"#;
    let old = Connected::repository(&[(WAITING, 200, TASKS)]).await;
    let empty = forgejo(&[(FORGEJO_QUEUE, 200, "null"), (WAITING, 200, TASKS)]).await;
    for (connected, queue, name) in [(old, QUEUE, "gitea-task"), (empty, FORGEJO_QUEUE, "forgejo-task")] {
        let jobs = connected.forge.queued_jobs().await.unwrap();
        assert_eq!(connected.requests().await, [queue, WAITING]);
        assert_eq!(jobs.len(), 2);
        let build = &jobs[0];
        assert_eq!(build.name, "build");
        assert_eq!(build.repository.as_deref(), Some("acme/web"));
        assert_eq!(
            (build.git_ref.as_deref(), build.sha.as_deref()),
            (Some("main"), Some("abc"))
        );
        let correlation = build.correlation.as_ref().unwrap();
        assert_eq!(
            (correlation.run_id.as_deref(), correlation.job_id.as_deref()),
            (Some("3"), Some("7"))
        );
        assert!(correlation.enqueued_at.is_some() && correlation.started_at.is_none());
        assert_eq!(jobs[1], ForgeJob::new(name));
    }
}

// ForgeTests.testGiteaQueuedJobsHoldFloorOnlyWhenQueueLooksEmpty, testGiteaQueuedJobsRealZeroOverridesFloor;
// GiteaClientTests.testTasksFallBackToCountPlaceholdersWhenEntriesAbsent; HostileForgeTests.testGiteaQueuedTaskCountIsClamped
#[tokio::test]
async fn a_server_that_only_counts_gives_placeholders_and_an_empty_one_the_floor() {
    for (floor, answer, expected) in [
        (0, NO_TASKS, 0),
        (2, NO_TASKS, 2),
        (2, r#"{"total_count":3}"#, 3),
        (0, r#"{"total_count":3,"entries":null}"#, 3),
        (0, r#"{"total_count":-5}"#, 0),
        (0, r#"{"total_count":9000000000000000000}"#, 1000),
        (0, r#"{"entries":[{"id":1}],"total_count":9}"#, 1),
        (0, "{}", 0),
    ] {
        let connected = Connected::with_floor(GiteaServer::Gitea, "acme/web", "1.23.0", floor, move |request| {
            route(&[(WAITING, 200, answer)], request)
        })
        .await;
        let jobs = connected.forge.queued_jobs().await.unwrap();
        assert_eq!(jobs.len(), expected, "{answer}");
        assert!(jobs.iter().all(|job| job.name == "gitea-task"));
    }
}

// ForgeTests.testGiteaQueuedJobsPropagateEndpointFailures; GiteaClientTests.testTasksSurfaceDecodingFailure
#[tokio::test]
async fn demand_that_cannot_be_read_is_an_error_not_an_empty_queue() {
    let cases: &[(&'static [Route], &str)] = &[
        (&[(QUEUE, 500, ""), (WAITING, 401, "")], "401"),
        (
            &[(QUEUE, 200, "[]"), (WAITING, 200, "not json")],
            "Could not decode Gitea response: tasks",
        ),
        (
            &[
                (QUEUE, 200, r#"{"jobs":7}"#),
                (WAITING, 200, r#"{"workflow_runs":[{"id":"x"}]}"#),
            ],
            "tasks",
        ),
    ];
    for &(table, message) in cases {
        let connected = Connected::repository(table).await;
        let error = connected.forge.queued_jobs().await.unwrap_err();
        assert!(error.to_string().contains(message), "{error}");
    }
}

/// Swift does the same. A real Gitea has no task list for an organization, so this is what an idle one answers.
#[tokio::test]
async fn an_organization_with_an_empty_queue_is_reported_as_404() {
    let connected = Connected::new(GiteaServer::Gitea, "acme", "1.26.4", |request| {
        let queue = "GET /api/v1/orgs/acme/actions/jobs";
        route(&[(queue, 200, r#"{"jobs":[],"total_count":0}"#)], request)
    })
    .await;
    let error = connected.forge.queued_jobs().await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("Gitea returned 404 for /api/v1/orgs/acme/actions/tasks"),
        "{error}"
    );
}

#[tokio::test]
async fn a_forgejo_whose_queue_cannot_be_read_is_asked_for_its_tasks() {
    const TASKS: Route = (WAITING, 200, r#"{"workflow_runs":[{"id":1,"name":"a"}]}"#);
    let cases: &[&[Route]] = &[&[TASKS], &[(FORGEJO_QUEUE, 200, r#"{"message":"no"}"#), TASKS]];
    for table in cases {
        let connected = forgejo(table).await;
        assert_eq!(connected.forge.queued_jobs().await.unwrap()[0].name, "a");
        assert_eq!(connected.requests().await, [FORGEJO_QUEUE, WAITING]);
    }
}

/// Swift shows an empty queue: nothing starts, and nothing says why.
#[tokio::test]
async fn a_forgejo_that_is_configured_as_gitea_says_so() {
    const FORGEJO: &str = "11.0.3+gitea-1.22.0";
    let problem = "the server of account 'work' is Forgejo, so kinhin does not see its waiting jobs";
    let empty = |request: &str| route(&[(WAITING, 200, NO_TASKS)], request);
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", FORGEJO, empty).await;
    let error = connected.forge.queued_jobs().await.unwrap_err();
    assert!(error.to_string().starts_with(problem), "{error}");
    let warning = format!("warn gitea: {problem}");
    let warnings = |connected: &Connected| {
        let log = connected.rig.log();
        log.iter().filter(|line| line.starts_with(&warning)).count()
    };
    assert_eq!(warnings(&connected), 1);

    // Runners that are always there take the jobs all the same.
    let connected = Connected::with_floor(GiteaServer::Gitea, "acme/web", FORGEJO, 1, empty).await;
    assert_eq!(connected.forge.queued_jobs().await.unwrap().len(), 1);
    assert_eq!(warnings(&connected), 1);

    // An empty queue is empty when the server has one, or is an old Gitea.
    let has_queue = |request: &str| route(&[(QUEUE, 200, r#"{"jobs":[]}"#), (WAITING, 200, NO_TASKS)], request);
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", FORGEJO, has_queue).await;
    assert_eq!(connected.forge.queued_jobs().await.unwrap(), []);
    for (server, version) in [(GiteaServer::Gitea, "1.23.0"), (GiteaServer::Forgejo, FORGEJO)] {
        let connected = Connected::new(server, "acme/web", version, empty).await;
        assert_eq!(connected.forge.queued_jobs().await.unwrap(), [], "{version}");
        assert_eq!(warnings(&connected), 0, "{version}");
    }
}

// GiteaClientTests.testTasksReadWorkflowRunsAndFilterByStatusClientSide, testRunningTasksRequestsRunningStatus,
// testRunningTasksReadsPastAFullPage; ForgeTests.testGiteaRunningJobsPreferRunningTasks
#[tokio::test]
async fn running_jobs_are_the_running_tasks_of_all_pages() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.24.0", |request| {
        if request == IN_PROGRESS {
            return (404, String::new());
        }
        let task = r#"{"id":#,"name":"t#","status":"running","runner_name":"vm-#","repo_full_name":"acme/web"}"#;
        let tasks = match page(request) {
            1 => entries(50, 1, task),
            // One was on the page before, and one has finished.
            2 => format!("{},{}", entries(49, 50, task), r#"{"id":2,"status":"success"}"#),
            _ => panic!("the second page reached the history"),
        };
        (200, format!(r#"{{"workflow_runs":[{tasks}]}}"#))
    })
    .await;
    let jobs = connected.forge.running_jobs().await.unwrap();
    assert_eq!(jobs.len(), 98);
    assert_eq!(jobs[97].runner_name.as_deref(), Some("vm-98"));
    assert_eq!(jobs[97].repository.as_deref(), Some("acme/web"));
    assert_eq!(jobs[97].correlation.as_ref().unwrap().job_id.as_deref(), Some("98"));
    let second = RUNNING.replace("page=1", "page=2");
    assert_eq!(connected.requests().await, [IN_PROGRESS, RUNNING, &second]);
    // The missing list is not asked for again.
    connected.forge.running_jobs().await.unwrap();
    assert_eq!(connected.requests().await.len(), 5);
}

/// A real Gitea 1.26.4 names no runner in its list of tasks.
#[tokio::test]
async fn running_jobs_are_the_jobs_in_progress_where_the_server_lists_them() {
    let table: &'static [Route] = &[(
        IN_PROGRESS,
        200,
        r#"{"total_count":4,"jobs":[
            {"id":5,"run_id":3,"run_attempt":2,"name":"build","status":"in_progress","runner_name":"vm-1",
             "url":"https://g/api/v1/repos/acme/web/actions/jobs/5","created_at":"2026-12-24T11:59:00Z",
             "started_at":"2026-12-24T12:00:00Z","completed_at":"1970-01-01T00:00:00Z"},
            {"id":5,"name":"build","runner_name":"vm-1"},
            {"id":6,"name":"starts","started_at":"1970-01-01T00:00:00Z","runner_name":"vm-2"},
            {"id":7,"name":"waits","status":"in_progress"}]}"#,
    )];
    let connected = Connected::repository(table).await;
    let jobs = connected.forge.running_jobs().await.unwrap();
    assert_eq!(connected.requests().await, [IN_PROGRESS]);
    let names: Vec<_> = jobs
        .iter()
        .map(|job| (job.name.as_str(), job.runner_name.as_deref(), job.repository.as_deref()))
        .collect();
    let repository = Some("acme/web");
    assert_eq!(
        names,
        [
            ("build", Some("vm-1"), repository),
            ("starts", Some("vm-2"), repository)
        ]
    );
    let date = |text| Timestamp::parse_iso8601(text);
    let build = JobCorrelation {
        run_id: Some("3".to_owned()),
        run_attempt: Some(2),
        job_id: Some("5".to_owned()),
        job_name: Some("build".to_owned()),
        repository: Some("acme/web".to_owned()),
        enqueued_at: date("2026-12-24T11:59:00Z"),
        started_at: date("2026-12-24T12:00:00Z"),
        ..JobCorrelation::default()
    };
    assert_eq!(jobs[0].correlation, Some(build));
    assert_eq!(jobs[1].correlation.as_ref().unwrap().started_at, None);

    // Nothing runs: a runner that still reads busy has just finished.
    let connected = Connected::repository(&[(IN_PROGRESS, 200, r#"{"total_count":0,"jobs":[]}"#)]).await;
    assert_eq!(connected.forge.running_jobs().await.unwrap(), []);
    assert_eq!(connected.requests().await, [IN_PROGRESS]);
    let failing = Connected::repository(&[(IN_PROGRESS, 401, "")]).await;
    assert!(failing.forge.running_jobs().await.is_err());
}

#[tokio::test]
async fn a_long_list_of_running_tasks_stops_after_four_pages() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.24.0", |request| {
        if request == IN_PROGRESS {
            return (404, String::new());
        }
        let tasks = entries(
            50,
            page(request) * 50,
            r#"{"id":#,"status":"running","runner_name":"r"}"#,
        );
        (200, format!(r#"{{"entries":[{tasks}]}}"#))
    })
    .await;
    assert_eq!(connected.forge.running_jobs().await.unwrap().len(), 200);
    assert_eq!(connected.requests().await.len(), 5);
}

// ForgeTests.testGiteaRunningJobsFallBackToBusyRunners
#[tokio::test]
async fn busy_runners_stand_in_for_tasks_without_a_runner() {
    const TASKS: &str = r#"{"workflow_runs":[{"id":1,"status":"running"}]}"#;
    let connected = Connected::repository(&[
        (RUNNING, 200, TASKS),
        (
            RUNNERS,
            200,
            r#"{"total_count":2,"runners":[{"id":1,"name":"a","busy":true},{"id":2,"name":"b","busy":false}]}"#,
        ),
    ])
    .await;
    let expected = ForgeJob {
        runner_name: Some("a".to_owned()),
        ..ForgeJob::new("gitea-task")
    };
    assert_eq!(connected.forge.running_jobs().await.unwrap(), [expected]);

    let connected = Connected::repository(&[(RUNNING, 200, TASKS), RUNNERS_MISSING]).await;
    assert_eq!(connected.forge.running_jobs().await.unwrap(), []);

    let cases: &[&'static [Route]] = &[&[(RUNNING, 401, "")], &[(RUNNING, 200, TASKS), (RUNNERS, 401, "")]];
    for table in cases {
        let connected = Connected::repository(table).await;
        assert!(connected.forge.running_jobs().await.is_err());
    }
}

/// The ids `runners` finds when `answer` gives the runner list. No runner in it reads idle.
async fn listed(answer: impl Fn(&str) -> String + Send + Sync + 'static) -> (Vec<String>, usize) {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", move |request| {
        (200, answer(request))
    })
    .await;
    let runners = connected.forge.runners().await.unwrap();
    let ids = runners.into_iter().map(|runner| runner.id).collect();
    (ids, connected.requests().await.len())
}

// ForgeTests.testNumericForgeDeletesRunnersByStringID, the paging of the runner list;
// HostileForgeTests.testRunnersSurviveAnyServerTotal, testRunnerListStopsAtThePageCapWhenEveryPageIsFull
#[tokio::test]
async fn every_page_of_runners_is_read_and_no_total_is_believed() {
    let runner = r#"{"id":#,"name":"r#","busy":true}"#;
    // Two pages, by the total.
    let (ids, asked) = listed(move |request| {
        let (count, first) = if page(request) == 1 { (50, 1) } else { (10, 51) };
        format!(r#"{{"total_count":60,"runners":[{}]}}"#, entries(count, first, runner))
    })
    .await;
    assert_eq!((ids.len(), asked), (60, 2));
    assert_eq!(ids[59], "60");
    // The server's own pages are smaller than asked for.
    let (ids, asked) = listed(move |request| {
        format!(
            r#"{{"total_count":60,"runners":[{}]}}"#,
            entries(30, page(request) * 30, runner)
        )
    })
    .await;
    assert_eq!((ids.len(), asked), (60, 2));
    // A bare array, until a short page.
    let (ids, asked) = listed(move |request| {
        let (count, first) = if page(request) == 1 { (50, 1) } else { (3, 51) };
        format!("[{}]", entries(count, first, runner))
    })
    .await;
    assert_eq!((ids.len(), asked), (53, 2));
    // The same page over and over.
    for total in ["9223372036854775807", "51"] {
        let (ids, asked) =
            listed(move |_| format!(r#"{{"total_count":{total},"runners":[{}]}}"#, entries(50, 1, runner))).await;
        assert_eq!((ids.len(), asked), (50, 2));
    }
    // A negative total.
    let (ids, asked) = listed(move |_| format!(r#"{{"total_count":-1,"runners":[{}]}}"#, entries(1, 1, runner))).await;
    assert_eq!((ids.len(), asked), (1, 1));
    // New runners on every page.
    let (ids, asked) = listed(move |request| format!("[{}]", entries(50, page(request) * 50, runner))).await;
    assert_eq!((ids.len(), asked), (1000, 20));
}

// UnlistedRunnerWatchTests, the memory of the 404 and the cached count
#[tokio::test]
async fn without_a_runner_list_only_the_running_tasks_are_known() {
    let connected = forgejo(&[
        RUNNERS_MISSING,
        (
            RUNNING,
            200,
            r#"{"workflow_runs":[{"id":1,"status":"running"},{"status":"success"},{"id":3}]}"#,
        ),
    ])
    .await;
    let Connected { rig, forge, .. } = &connected;
    assert_eq!(
        forge.unlisted_runner_activity(false).await.unwrap(),
        None,
        "nobody has asked for the list yet"
    );
    assert_eq!(forge.runners().await.unwrap(), []);
    assert_eq!(forge.runners().await.unwrap(), []);
    assert_eq!(connected.requests().await, [RUNNERS]);
    assert_eq!(
        rig.log(),
        ["info forgejo: this server has no runner list (Gitea < 1.24, Forgejo); watching running tasks instead"]
    );

    assert_eq!(forge.unlisted_runner_activity(false).await.unwrap(), Some(2));
    assert_eq!(forge.unlisted_runner_activity(false).await.unwrap(), Some(2));
    assert_eq!(connected.requests().await, [RUNNERS, RUNNING]);
    assert_eq!(forge.unlisted_runner_activity(true).await.unwrap(), Some(2));
    assert_eq!(connected.requests().await, [RUNNERS, RUNNING, RUNNING]);

    rig.clock.advance(Duration::from_mins(10));
    assert_eq!(
        forge.unlisted_runner_activity(false).await.unwrap(),
        None,
        "the server may have a list by now"
    );
    forge.runners().await.unwrap();
    assert_eq!(connected.requests().await.len(), 4);
}

// GiteaClientTests.testActiveTaskCountSeesOnlyUnfinishedTasks, testActiveTaskCountPagesPastAFullPageOfFinishedTasks,
// testTaskEntriesWithUnknownShapesStillCount
#[tokio::test]
async fn running_tasks_are_looked_for_behind_finished_ones() {
    async fn count(tasks: impl Fn(usize) -> String + Send + Sync + 'static) -> (Option<usize>, usize) {
        let connected = Connected::new(GiteaServer::Forgejo, "acme/web", "11.0.3", move |request| {
            if request.contains("/runners") {
                return (404, String::new());
            }
            (
                200,
                format!(r#"{{"total_count":900,"workflow_runs":[{}]}}"#, tasks(page(request))),
            )
        })
        .await;
        connected.forge.runners().await.unwrap();
        let count = connected.forge.unlisted_runner_activity(true).await.unwrap();
        (count, connected.requests().await.len() - 1)
    }
    let finished = r#"{"id":#,"status":"success"}"#;
    let second_page = count(move |page| match page {
        1 => entries(50, 1, finished),
        _ => r#"{"id":99,"status":"running","repository":[1],"run_number":"7"}"#.to_owned(),
    });
    assert_eq!(second_page.await, (Some(1), 2));
    assert_eq!(count(move |_| entries(50, 1, finished)).await, (Some(0), 4));
    assert_eq!(count(move |_| entries(3, 1, finished)).await, (Some(0), 1));
}

#[tokio::test]
async fn activity_that_cannot_be_read_is_an_error() {
    let connected = forgejo(&[RUNNERS_MISSING, (RUNNING, 403, "no")]).await;
    connected.forge.runners().await.unwrap();
    let error = connected.forge.unlisted_runner_activity(false).await.unwrap_err();
    assert!(error.to_string().contains("403"), "{error}");
}

// ForgeTests.testNumericForgeDeletesRunnersByStringID
#[tokio::test]
async fn a_runner_is_deleted_by_its_number() {
    const DELETE: &str = "DELETE /api/v1/repos/acme/web/actions/runners/42";
    let connected = Connected::repository(&[(DELETE, 204, "")]).await;
    connected.forge.delete_runner("42").await.unwrap();
    let error = connected.forge.delete_runner("../1").await.unwrap_err();
    assert_eq!(error.to_string(), "'../1' is not a Gitea runner id");
    assert_eq!(connected.requests().await, [DELETE]);
    let error = connected.forge.delete_runner("43").await.unwrap_err();
    assert!(error.to_string().contains("404"), "{error}");
}

// GiteaRunnersFinishedTests
#[tokio::test]
async fn a_finished_job_shows_that_its_runner_ran() {
    const FINISHED: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=completed&page=1&limit=50";
    let connected = Connected::repository(&[(
        FINISHED,
        200,
        r#"{"jobs":[{"status":"completed","runner_name":"vm-1"},{"status":"completed","runner_name":"other"},
            {"status":"in_progress","runner_name":"vm-2"},{"status":"completed"}]}"#,
    )])
    .await;
    let forge = &connected.forge;
    let finished = forge.runners_reported_finished(&owned(&["vm-1", "vm-2", "vm-3"])).await;
    assert_eq!(finished, BTreeSet::from(["vm-1".to_owned()]));
    assert_eq!(forge.runners_reported_finished(&[]).await, BTreeSet::new());
    assert_eq!(connected.requests().await, [FINISHED]);

    let connected = Connected::repository(&[(FINISHED, 200, "{}")]).await;
    assert_eq!(
        connected.forge.runners_reported_finished(&owned(&["vm-1"])).await,
        BTreeSet::new()
    );

    let failing = Connected::repository(&[]).await;
    assert_eq!(
        failing.forge.runners_reported_finished(&owned(&["vm-1"])).await,
        BTreeSet::new()
    );
    let log = failing.rig.log();
    assert!(
        log[0].starts_with("debug gitea: could not read the finished tasks: "),
        "{log:?}"
    );
}

#[tokio::test]
async fn at_most_four_pages_of_finished_jobs_are_read() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", |request| {
        let jobs = entries(50, page(request) * 50, r#"{"status":"completed","runner_name":"r#"}"#);
        (200, format!(r#"{{"jobs":[{jobs}]}}"#))
    })
    .await;
    let finished = connected
        .forge
        .runners_reported_finished(&owned(&["r50", "r249", "r250"]))
        .await;
    assert_eq!(finished, owned(&["r50", "r249"]).into_iter().collect());
    assert_eq!(connected.requests().await.len(), 4);
}

// HostileForgeInputTests.testEveryForgeDecodePathSurvivesHostileJSON
#[tokio::test]
async fn no_answer_makes_a_request_panic() {
    let deep = "[".repeat(100_000);
    for body in [
        "",
        "null",
        "[]",
        "{}",
        "0",
        "\"x\"",
        "[null]",
        "{\"jobs\":[null]}",
        "{\"runners\":{}}",
        "\u{0}",
        &deep,
        r#"{"total_count":1e999}"#,
        r#"{"total_count":99999999999999999999,"workflow_runs":[]}"#,
        r#"{"jobs":[{"name":"a","labels":"x"}],"total_count":0}"#,
        r#"[{"id":1.5,"name":""}]"#,
    ] {
        let body = body.to_owned();
        let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", move |_| (200, body.clone())).await;
        let forge = &connected.forge;
        let runners: Vec<ForgeRunner> = forge.runners().await.unwrap_or_default();
        let queued = forge.queued_jobs().await.unwrap_or_default();
        let running = forge.running_jobs().await.unwrap_or_default();
        assert_eq!((runners.len(), queued.len(), running.len()), (0, 0, 0));
        assert!(forge.pipeline_detail("r", None).await.unwrap_or_default().is_none());
        assert!(forge.runners_reported_finished(&owned(&["r"])).await.is_empty());
    }
}
