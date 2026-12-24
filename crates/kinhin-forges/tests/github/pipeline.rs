//! The run a runner has a job of.

use kinhin_domain::{Forge as _, PipelineGranularity, PipelineStepState};

use crate::{Connected, MINE, job, job_list, jobs, run, run_list, runs};

// GitHubClientTests, pipelineDetail
#[tokio::test]
async fn a_runner_shows_all_jobs_of_its_run() {
    let connected = Connected::new("acme/web", |request| {
        let body = match request {
            _ if request == runs("queued") => run_list(&[]),
            _ if request == runs("in_progress") => {
                let many: Vec<_> = (1..=12).map(|id| run(id, "acme/web", "acme/web")).collect();
                run_list(&many)
            }
            _ if request == jobs(2) => job_list(&[
                job(20, "completed", MINE, r#""kinhin-1""#),
                job(21, "queued", MINE, "null"),
            ]),
            _ if request == jobs(3) => job_list(&[
                job(30, "queued", MINE, "null")
                    .replace(r#""started_at":"2026-12-24T12:00:05Z""#, r#""started_at":null"#),
                job(31, "in_progress", MINE, r#""kinhin-1""#),
            ]),
            _ => job_list(&[]),
        };
        (200, body)
    })
    .await;
    let detail = connected
        .forge
        .pipeline_detail("kinhin-1", None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(connected.requests().await.len(), 2 + 5, "the later runs are not read");
    assert_eq!(
        (detail.title.as_str(), detail.state),
        ("CI", PipelineStepState::Running)
    );
    assert_eq!(detail.granularity, PipelineGranularity::Step);
    assert_eq!(detail.url.as_deref(), Some("https://github.com/acme/web/runs/30"));
    assert_eq!(
        detail.started_at.unwrap().timestamp().to_iso8601(),
        "2026-12-24T12:00:05Z"
    );
    assert_eq!(detail.git_ref.as_deref(), Some("main"));
    let current = detail.current_job().unwrap();
    assert_eq!(current.log_ref.as_deref(), Some("acme/web|31"));
    assert_eq!(current.runner_name.as_deref(), Some("kinhin-1"));
    let steps: Vec<_> = current
        .steps
        .iter()
        .map(|step| (step.name.as_str(), step.state))
        .collect();
    assert_eq!(
        steps,
        [
            ("First", PipelineStepState::Succeeded),
            ("Second", PipelineStepState::Pending)
        ]
    );
    assert_eq!(connected.forge.pipeline_detail("kinhin-9", None).await.unwrap(), None);
}

#[tokio::test]
async fn a_job_without_a_workflow_name_gives_its_own() {
    let connected = Connected::new("acme/web", |request| {
        let body = if request.contains("/jobs?") {
            let bare = r#"{"id":1,"run_id":1,"name":"bare","status":"in_progress","runner_name":"r"}"#;
            job_list(&[bare.to_owned()])
        } else {
            run_list(&[run(1, "acme/web", "acme/web")])
        };
        (200, body)
    })
    .await;
    let detail = connected.forge.pipeline_detail("r", None).await.unwrap().unwrap();
    assert_eq!((detail.title.as_str(), detail.started_at), ("bare", None));
}
