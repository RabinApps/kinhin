//! The live view of a job and its log.

use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeId, PipelineGranularity, PipelineJob, PipelineLogScope, PipelineStepState};

use crate::{Connected, Route};

const RUNNING: &str = "GET /api/v4/projects/7/jobs?scope%5B%5D=running&per_page=100&page=1";
const PIPELINE: &str = "GET /api/v4/projects/7/pipelines/55";
const PIPELINE_JOBS: &str = "GET /api/v4/projects/7/pipelines/55/jobs?per_page=100";
const TRACE: &str = "GET /api/v4/projects/7/jobs/2/trace";
const NO_TIME_AGO: Duration = Duration::from_millis(9_999);

const TABLE: &[Route] = &[
    (
        RUNNING,
        200,
        r#"[{"id":2,"name":"test","tag_list":["macos"],"ref":"main","commit":{"id":"abc"},
             "runner":{"description":"kinhin-1"},"pipeline":{"id":55}},
            {"id":3,"name":"lost","tag_list":["macos"],"runner":{"description":"kinhin-3"}}]"#,
    ),
    (
        PIPELINE,
        200,
        r#"{"id":55,"status":"running","started_at":"2026-12-24T12:00:00Z",
            "web_url":"https://gitlab.com/acme/api/-/pipelines/55"}"#,
    ),
    (
        PIPELINE_JOBS,
        200,
        r#"[{"id":2,"name":"test","stage":"test","status":"running","web_url":"https://gitlab.com/acme/api/-/jobs/2"},
            {"id":1,"name":"build","status":"success","started_at":"2026-12-24T12:00:00Z",
             "finished_at":"2026-12-24T12:01:00Z"}]"#,
    ),
    (
        TRACE,
        200,
        "section_start:1:prepare\r\u{1b}[0Ksetting up\nplain\r\nold\rnew\n",
    ),
];

// GitLabPipelineDetailTests.testDetailListsThePipelinesJobs and testDetailReusesTheRecentRunningJobsRead
#[tokio::test]
async fn a_pipeline_lists_its_jobs_in_order() {
    let connected = Connected::project(TABLE).await;
    let found = connected
        .forge
        .pipeline_detail("kinhin-1", None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!((found.forge, found.title.as_str()), (ForgeId::GitLab, "Pipeline #55"));
    assert_eq!(found.granularity, PipelineGranularity::Job);
    assert_eq!(found.state, PipelineStepState::Running);
    assert_eq!(found.url.as_deref(), Some("https://gitlab.com/acme/api/-/pipelines/55"));
    assert_eq!(found.repository.as_deref(), Some("acme/api"));
    // The pipeline named neither, so these are the job's.
    assert_eq!(
        (found.git_ref.as_deref(), found.sha.as_deref()),
        (Some("main"), Some("abc"))
    );
    assert!(found.started_at.is_some());
    let jobs: Vec<_> = found
        .jobs
        .iter()
        .map(|job| (job.name.as_str(), job.state, job.is_current, job.log_ref.as_deref()))
        .collect();
    let expected = [
        ("build", PipelineStepState::Succeeded, false, Some("7|1")),
        ("test › test", PipelineStepState::Running, true, Some("7|2")),
    ];
    assert_eq!(jobs, expected);
    assert!(found.jobs[0].started_at.is_some() && found.jobs[0].finished_at.is_some());
    assert_eq!(
        found.jobs[1].url.as_deref(),
        Some("https://gitlab.com/acme/api/-/jobs/2")
    );

    let reads = async || {
        let requests = connected.requests().await.into_iter();
        requests.filter(|request| request == RUNNING).count()
    };
    connected.rig.clock.advance(NO_TIME_AGO);
    connected
        .forge
        .pipeline_detail("kinhin-1", None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(reads().await, 1);
    connected.rig.clock.advance(Duration::from_millis(1));
    connected
        .forge
        .pipeline_detail("kinhin-1", None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(reads().await, 2);
    // Not in that read, so perhaps newer than it.
    assert_eq!(connected.forge.pipeline_detail("kinhin-2", None).await.unwrap(), None);
    assert_eq!(reads().await, 3);
    // GitLab did not say which pipeline this one is in.
    assert_eq!(connected.forge.pipeline_detail("kinhin-3", None).await.unwrap(), None);
}

#[tokio::test]
async fn a_pipeline_that_cannot_be_read_is_an_error() {
    for known in 0..=2 {
        let table = TABLE.get(..known).unwrap();
        let connected = Connected::project(table).await;
        assert!(connected.forge.pipeline_detail("kinhin-1", None).await.is_err());
    }
}

// PipelineLogFetchTests.testGitLabTraceIsCleanedAndJobScoped
#[tokio::test]
async fn a_log_is_that_of_the_whole_job() {
    let connected = Connected::project(TABLE).await;
    let job = |log_ref: Option<&str>| PipelineJob {
        log_ref: log_ref.map(str::to_owned),
        ..PipelineJob::new("2", "test", PipelineStepState::Running)
    };
    let log = connected
        .forge
        .pipeline_log(&job(Some("7|2")), None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(log.text, "setting up\nplain\nnew\n");
    assert_eq!((log.scope, log.truncated), (PipelineLogScope::Job, false));
    let received = connected.server.received_requests().await.unwrap();
    assert_eq!(received.last().unwrap().headers["accept"], "text/plain");
    for unusable in [None, Some("7"), Some("x|2"), Some("7|../2")] {
        assert_eq!(connected.forge.pipeline_log(&job(unusable), None).await.unwrap(), None);
    }
    assert_eq!(connected.requests().await, [TRACE]);
    assert!(connected.forge.pipeline_log(&job(Some("7|9")), None).await.is_err());
}
