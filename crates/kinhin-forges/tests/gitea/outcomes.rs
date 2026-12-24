//! The job a runner has, and what became of it.

use kinhin_domain::{
    Forge as _, InstanceId, InstanceNaming, JobCorrelation, JobOutcome, JobResult, PipelineGranularity,
    PipelineStepState, ReferenceDate, Timestamp,
};
use kinhin_forges::gitea::GiteaServer;

use crate::{Connected, Route, actions};

const RUNNING: &str = "GET /api/v1/repos/acme/web/actions/tasks?status=running&page=1&limit=50";
const IN_PROGRESS: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=in_progress&page=1&limit=50";
const TASKS: &str = "GET /api/v1/repos/acme/web/actions/tasks?page=1&limit=50";
const FINISHED: &str = "GET /api/v1/repos/acme/web/actions/jobs?status=completed&page=1&limit=50";

fn at(date: &str) -> Timestamp {
    Timestamp::parse_iso8601(date).unwrap()
}

// GiteaPipelineDetailTests.testDetailIsTheRunnersTask; TelemetryForgeOutcomeGiteaAzureTests.testGiteaRunningTask…
#[tokio::test]
async fn the_pipeline_of_a_runner_is_its_one_task() {
    let connected = Connected::repository(&[(
        RUNNING,
        200,
        r#"{"workflow_runs":[{"id":6,"runner_name":"other"},
            {"id":7,"name":"build","status":"running","runner_name":"vm-1","head_branch":"main","head_sha":"abc",
             "repository":"acme/web","url":"https://g/r/7","display_title":"Fix it","run_number":3,
             "run_started_at":"2026-12-24T12:00:00Z"},
            {"id":8,"name":"test","runner_name":"vm-2","run_number":4},
            {"runner_name":"vm-3"}]}"#,
    )])
    .await;
    let forge = &connected.forge;
    let detail = forge.pipeline_detail("vm-1", Some("ignored")).await.unwrap().unwrap();
    assert_eq!(detail.title, "Fix it");
    assert_eq!(detail.repository.as_deref(), Some("acme/web"));
    assert_eq!(
        (detail.git_ref.as_deref(), detail.sha.as_deref()),
        (Some("main"), Some("abc"))
    );
    assert_eq!(detail.url.as_deref(), Some("https://g/r/7"));
    assert_eq!(
        (detail.state, detail.granularity),
        (PipelineStepState::Running, PipelineGranularity::Job)
    );
    assert_eq!(Some(detail.fetched_at.timestamp()), Some(at("2026-12-24T12:30:45Z")));
    assert_eq!(
        detail.started_at.map(ReferenceDate::timestamp),
        Some(at("2026-12-24T12:00:00Z"))
    );
    let [job] = detail.jobs.as_slice() else {
        panic!("one job, not {:?}", detail.jobs);
    };
    assert_eq!(
        (job.id.as_str(), job.name.as_str(), job.is_current),
        ("7", "build", true)
    );
    assert_eq!((&job.started_at, &job.url), (&detail.started_at, &detail.url));
    assert!(job.steps.is_empty());

    for (runner, title, id) in [("vm-2", "Run #4", "8"), ("vm-3", "gitea-task", "gitea-task")] {
        let detail = forge.pipeline_detail(runner, None).await.unwrap().unwrap();
        assert_eq!((detail.title.as_str(), detail.jobs[0].id.as_str()), (title, id));
    }
    assert!(forge.pipeline_detail("vm-4", None).await.unwrap().is_none());

    let failing = Connected::repository(&[]).await;
    assert!(failing.forge.pipeline_detail("vm-1", None).await.is_err());
}

#[tokio::test]
async fn the_pipeline_of_a_runner_is_its_job_where_the_server_lists_jobs() {
    let connected = Connected::repository(&[(
        IN_PROGRESS,
        200,
        r#"{"total_count":2,"jobs":[{"id":4,"name":"other","runner_name":"vm-2"},
            {"id":5,"run_id":3,"name":"build","status":"in_progress","runner_name":"vm-1","head_branch":"main",
             "head_sha":"abc","html_url":"https://g/acme/web/actions/runs/3/jobs/5",
             "started_at":"2026-12-24T12:00:00Z"}]}"#,
    )])
    .await;
    let detail = connected.forge.pipeline_detail("vm-1", None).await.unwrap().unwrap();
    assert_eq!(connected.requests().await, [IN_PROGRESS]);
    assert_eq!((detail.title.as_str(), detail.jobs[0].id.as_str()), ("build", "5"));
    assert_eq!(detail.repository.as_deref(), Some("acme/web"));
    assert_eq!(
        (detail.git_ref.as_deref(), detail.sha.as_deref()),
        (Some("main"), Some("abc"))
    );
    assert_eq!(detail.url.as_deref(), Some("https://g/acme/web/actions/runs/3/jobs/5"));
    assert_eq!(
        detail.jobs[0].started_at.map(ReferenceDate::timestamp),
        Some(at("2026-12-24T12:00:00Z"))
    );
}

/// The ids of jobs are not those of tasks, so a job from the list of jobs is asked for as such.
#[tokio::test]
async fn a_job_has_an_outcome_once_it_is_completed() {
    const JOB: &str = "GET /api/v1/repos/acme/web/actions/jobs/";
    let connected = Connected::new(GiteaServer::Gitea, "acme", "1.26.4", |request| {
        let body = match request.strip_prefix(JOB) {
            Some("1") => r#"{"id":1,"status":"in_progress","started_at":"2026-12-24T12:00:00Z"}"#,
            Some("2") => {
                r#"{"id":2,"status":"completed","conclusion":"failure","started_at":"2026-12-24T12:00:00Z",
                "completed_at":"2026-12-24T12:05:00Z","steps":[
                    {"name":"b","number":1,"status":"completed","conclusion":"failure"},
                    {"name":"a","number":0,"status":"completed","conclusion":"success"}]}"#
            }
            Some("3") => {
                r#"{"id":3,"status":"completed","conclusion":"cancelled","started_at":"1970-01-01T00:00:00Z",
                "completed_at":"1970-01-01T00:00:00Z"}"#
            }
            Some("4") => return (403, String::new()),
            _ => return (404, String::new()),
        };
        (200, body.to_owned())
    })
    .await;
    let job = |id: &str, repository: Option<&str>| JobCorrelation {
        run_attempt: Some(1),
        job_id: Some(id.to_owned()),
        repository: repository.map(str::to_owned),
        ..JobCorrelation::default()
    };
    let forge = &connected.forge;
    let outcome = async |id| forge.job_outcome(&job(id, Some("acme/web"))).await;
    assert_eq!(outcome("1").await.unwrap(), Some(JobOutcome::default()));
    let failed = outcome("2").await.unwrap().unwrap();
    assert_eq!(failed.result, Some(JobResult::Failure));
    assert_eq!(
        (failed.started_at, failed.completed_at),
        (Some(at("2026-12-24T12:00:00Z")), Some(at("2026-12-24T12:05:00Z")))
    );
    let steps: Vec<_> = failed.steps.iter().map(|step| step.name.as_str()).collect();
    assert_eq!(steps, ["a", "b"]);
    let cancelled = JobOutcome {
        result: Some(JobResult::Cancellation),
        ..JobOutcome::default()
    };
    assert_eq!(outcome("3").await.unwrap(), Some(cancelled));
    assert!(outcome("4").await.is_err());
    assert_eq!(outcome("5").await.unwrap(), None);
    assert!(forge.job_outcome(&job("1", Some("../x"))).await.is_err());
    assert_eq!(forge.job_outcome(&job("1", None)).await.unwrap(), None);
    assert_eq!(connected.requests().await.len(), 5);
}

// TelemetryForgeOutcomeGiteaAzureTests.testGiteaFinishedTaskReportsItsVerdictAndTimes,
// testGiteaRunningOrMissingTaskHasNoVerdict
#[tokio::test]
async fn a_task_has_an_outcome_once_it_is_finished() {
    let connected = Connected::repository(&[(
        TASKS,
        200,
        r#"{"workflow_runs":[{"id":1,"status":"running"},
            {"id":2,"status":"failure","run_started_at":"2026-12-24T12:00:00Z","updated_at":"2026-12-24T12:05:00Z",
             "created_at":"yesterday"},
            {"id":3,"status":"unknown"}]}"#,
    )])
    .await;
    for (id, expected) in [
        (Some("1"), Some(JobOutcome::default())),
        (
            Some("2"),
            Some(JobOutcome {
                result: Some(JobResult::Failure),
                started_at: Some(at("2026-12-24T12:00:00Z")),
                completed_at: Some(at("2026-12-24T12:05:00Z")),
                ..JobOutcome::default()
            }),
        ),
        (Some("3"), Some(JobOutcome::default())),
        (Some("4"), None),
        (Some("x"), None),
        (None, None),
    ] {
        let job = JobCorrelation {
            job_id: id.map(str::to_owned),
            ..JobCorrelation::default()
        };
        assert_eq!(connected.forge.job_outcome(&job).await.unwrap(), expected, "{id:?}");
    }
    assert_eq!(connected.requests().await, [TASKS; 4]);
}

#[tokio::test]
async fn a_task_is_looked_for_on_two_pages() {
    let connected = Connected::new(GiteaServer::Gitea, "acme/web", "1.25.5", |_| {
        (
            200,
            format!(r#"{{"workflow_runs":[{}]}}"#, vec![r#"{"id":1}"#; 50].join(",")),
        )
    })
    .await;
    let job = JobCorrelation {
        job_id: Some("2".to_owned()),
        ..JobCorrelation::default()
    };
    assert_eq!(connected.forge.job_outcome(&job).await.unwrap(), None);
    assert_eq!(
        connected.requests().await,
        [actions("/tasks?page=1&limit=50"), actions("/tasks?page=2&limit=50")]
    );

    let failing = Connected::repository(&[]).await;
    assert!(failing.forge.job_outcome(&job).await.is_err());
}

// GiteaRunnersFinishedTests.testTheVerdictOfTheCompletedJobOfAVMIsFoundByItsRunner,
// testAMultiRunnerVMMatchesItsOwnRunnersOnly
#[tokio::test]
async fn the_outcome_of_an_instance_is_that_of_its_runners_last_job() {
    const TABLE: &[Route] = &[(
        FINISHED,
        200,
        r#"{"jobs":[{"status":"in_progress","runner_name":"kinhin-aa","conclusion":"failure"},
            {"status":"completed"},
            {"status":"completed","runner_name":"kinhin-aa1","conclusion":"failure"},
            {"status":"completed","runner_name":"kinhin-aa","conclusion":"success",
             "started_at":"2026-12-24T12:00:00Z","completed_at":"2026-12-24T12:01:00Z"},
            {"status":"completed","runner_name":"kinhin-aa","conclusion":"cancelled"},
            {"status":"completed","runner_name":"kinhin-bb-r2","conclusion":"skipped"}]}"#,
    )];
    let connected = Connected::repository(TABLE).await;
    let success = JobOutcome {
        result: Some(JobResult::Success),
        started_at: Some(at("2026-12-24T12:00:00Z")),
        completed_at: Some(at("2026-12-24T12:01:00Z")),
        ..JobOutcome::default()
    };
    let skipped = JobOutcome {
        result: Some(JobResult::Skip),
        ..JobOutcome::default()
    };
    for (instance, expected) in [
        ("kinhin-aa", Some(success)),
        ("kinhin-bb", Some(skipped)),
        ("kinhin-cc", None),
    ] {
        let outcome = connected
            .forge
            .job_outcome_of_instance(&instance_id(instance))
            .await
            .unwrap();
        assert_eq!(outcome, expected, "{instance}");
    }
    let failing = Connected::repository(&[]).await;
    assert!(
        failing
            .forge
            .job_outcome_of_instance(&instance_id("kinhin-aa"))
            .await
            .is_err()
    );
}

fn instance_id(name: &str) -> InstanceId {
    InstanceNaming::default().instance_id(name).unwrap()
}
