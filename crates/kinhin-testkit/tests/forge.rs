//! The fake forges behave like the Swift ones the engine tests were written against.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{
    ErrorCategory, FinishedJob, Forge, ForgeError, ForgeExitSemantics, ForgeJob, ForgeRateLimit, ForgeRegistration,
    ForgeRunner, InstanceNaming, JobCorrelation, JobOutcome, JobResult, PipelineDetail, PipelineJob, PipelineLog,
    PipelineLogScope, PipelineStepState, Secret, Timestamp,
};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::{FakeForge, FakeQueue, ForgeOperation};

fn texts(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|text| (*text).to_owned()).collect()
}

fn offline() -> ForgeError {
    FakeError::new("offline").into()
}

#[test]
fn each_fake_describes_itself_as_its_forge_does() {
    let (github, gitea, gitlab) = (FakeForge::github(), FakeForge::gitea(), FakeForge::gitlab());
    assert_eq!(
        [github.name(), gitea.name(), gitlab.name()],
        ["github", "gitea", "gitlab"]
    );
    assert_eq!(github.registration(), ForgeRegistration::SharedShortLived);
    assert_eq!(gitea.registration(), ForgeRegistration::SharedLongLived);
    assert_eq!(gitlab.registration(), ForgeRegistration::PerRunner);
    assert_eq!(github.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert_eq!(gitea.exit_semantics(), ForgeExitSemantics::IdleGrace);
    assert_eq!(gitlab.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert!(gitea.removes_one_job_runners() && !github.removes_one_job_runners());
    assert_eq!([github.labels(), gitea.labels()], [vec![], texts(&["kinhin"])]);
    assert_eq!(github.registration_url(), "https://github.com/acme/widgets");
    assert_eq!(gitlab.registration_url(), "https://gitlab.example.com");
    assert!(!gitea.attributes_by_repo() && gitea.with_scope("acme").attributes_by_repo());
}

#[tokio::test]
async fn each_forge_hands_out_its_kind_of_token() {
    let names = texts(&["a", "b"]);
    let tokens = |tokens: BTreeMap<String, Secret<String>>| {
        tokens
            .into_values()
            .map(|token| token.expose().clone())
            .collect::<Vec<_>>()
    };

    let github = FakeForge::github();
    assert_eq!(github.mint_registration_token().await.unwrap().expose(), "RT-1");
    assert_eq!(
        tokens(github.registration_tokens(&names, &[]).await.unwrap()),
        ["RT-2", "RT-2"]
    );
    assert_eq!(github.control().count(ForgeOperation::MintToken), 2);

    let gitea = FakeForge::gitea();
    assert_eq!(
        tokens(gitea.registration_tokens(&names, &[]).await.unwrap()),
        ["gt", "gt"]
    );

    let gitlab = FakeForge::gitlab();
    assert_eq!(
        tokens(gitlab.registration_tokens(&names, &[]).await.unwrap()),
        ["glrt-a", "glrt-b"]
    );
    assert_eq!(gitlab.control().subjects(ForgeOperation::MintRunnerToken), names);
    let error = gitlab.mint_registration_token().await.unwrap_err();
    let message = "runner registration failed on gitlab: GitLab has no shared registration token";
    assert_eq!(error.to_string(), message);
}

#[tokio::test]
async fn a_refused_token_is_an_auth_problem() {
    let github = FakeForge::github();
    let forbidden = || FakeError::auth("Resource not accessible by personal access token").into();
    github.control().fail_always(ForgeOperation::MintToken, forbidden);
    for _ in 0..2 {
        assert_eq!(
            github.mint_registration_token().await.unwrap_err().category(),
            ErrorCategory::Auth
        );
        assert!(github.registration_tokens(&texts(&["a"]), &[]).await.is_err());
    }
    let gitlab = FakeForge::gitlab();
    gitlab.control().fail_after(ForgeOperation::MintRunnerToken, 1, offline);
    assert!(
        gitlab.registration_tokens(&texts(&["a", "b"]), &[]).await.is_err(),
        "one runner without a token"
    );
}

// ForgeTests.testNumericForgeDeletesRunnersByStringID
#[tokio::test]
async fn runners_come_and_go() {
    let forge = FakeForge::github();
    forge.register("kinhin-1", true);
    forge.register("kinhin-2", false);
    forge.register("kinhin-3", false);
    forge.deregister("kinhin-3");
    let (first, second) = (
        ForgeRunner::online("1", "kinhin-1", true),
        ForgeRunner::online("2", "kinhin-2", false),
    );
    assert_eq!(forge.runners().await.unwrap(), [first, second.clone()]);

    forge.delete_runner("1").await.unwrap();
    assert_eq!(forge.fresh_runners().await.unwrap(), [second]);
    let error = forge.delete_runner("not-a-number").await.unwrap_err();
    assert_eq!(error.to_string(), "'not-a-number' is not a GitHub runner id");
    assert_eq!(
        forge.control().subjects(ForgeOperation::DeleteRunner),
        ["1"],
        "a bad id costs no request"
    );

    forge.control().fail_always(ForgeOperation::DeleteRunner, offline);
    assert!(forge.delete_runner("2").await.is_err());
    assert_eq!(forge.runners().await.unwrap().len(), 1, "it is still there");

    forge.set_runners(vec![]);
    assert_eq!(forge.runners().await.unwrap(), []);
    forge.control().fail_next(ForgeOperation::Runners, offline);
    assert!(forge.runners().await.is_err());
}

// ForgeTests.testGitHubForgeMapsUnifiedSurface, the queue.
#[tokio::test]
async fn queued_jobs_carry_what_the_forge_reveals() {
    let queue = FakeQueue {
        depth: 3,
        refs: texts(&["main", "dev"]),
        shas: texts(&["s1"]),
        extra_labels: texts(&["xcode"]),
        is_fork: true,
        ..FakeQueue::default()
    };
    let job = |index: usize, git_ref: &str| ForgeJob {
        git_ref: Some(git_ref.to_owned()),
        sha: Some("s1".to_owned()),
        is_fork: true,
        ..ForgeJob::new(format!("job {index}"))
    };
    let base = [job(0, "main"), job(1, "dev"), job(2, "main")];
    let with = |change: fn(&mut ForgeJob)| {
        let mut jobs = base.to_vec();
        jobs.iter_mut().for_each(change);
        jobs
    };

    let github = FakeForge::github();
    github.set_queue(FakeQueue {
        repositories: texts(&["acme/ios"]),
        ..queue.clone()
    });
    let expected = with(|job| {
        job.repository = Some("acme/ios".to_owned());
        job.labels = Some(texts(&["xcode"]));
        job.fork_known = true;
    });
    assert_eq!(github.queued_jobs().await.unwrap(), expected);

    let gitea = FakeForge::gitea();
    gitea.set_queue(queue.clone());
    assert_eq!(
        gitea.queued_jobs().await.unwrap(),
        with(|job| job.repository = Some("acme/api".to_owned()))
    );

    let gitlab = FakeForge::gitlab();
    gitlab.set_queue(queue);
    let expected = with(|job| {
        job.repository = Some("acme/api".to_owned());
        job.labels = Some(texts(&["kinhin", "xcode"]));
    });
    assert_eq!(gitlab.queued_jobs().await.unwrap(), expected);

    github.set_queue(FakeQueue {
        depth: 1,
        ..FakeQueue::default()
    });
    let plain = ForgeJob {
        labels: Some(vec![]),
        fork_known: true,
        ..ForgeJob::new("job 0")
    };
    assert_eq!(github.queued_jobs().await.unwrap(), [plain]);
    github.control().fail_next(ForgeOperation::QueuedJobs, offline);
    assert_eq!(github.queued_jobs().await.unwrap_err().to_string(), "offline");
}

#[tokio::test]
async fn running_jobs_and_reports_are_scripted() {
    let forge = FakeForge::github();
    let running = ForgeJob {
        runner_name: Some("kinhin-1".to_owned()),
        ..ForgeJob::new("build")
    };
    forge.set_running_jobs(vec![running.clone()]);
    assert_eq!(forge.running_jobs().await.unwrap(), [running]);
    forge.control().fail_next(ForgeOperation::RunningJobs, offline);
    assert!(forge.running_jobs().await.is_err());

    forge.report_finished("kinhin-1");
    let finished = forge.runners_reported_finished(&texts(&["kinhin-1", "kinhin-2"])).await;
    assert_eq!(finished, BTreeSet::from(["kinhin-1".to_owned()]));

    assert_eq!(forge.runners_limited_to_one_job(), None);
    forge.mark_runners_not_limited_to_one_job();
    assert_eq!(forge.runners_limited_to_one_job(), Some(false));
    forge.set_limited_to_one_job(Some(true));
    assert_eq!(forge.runners_limited_to_one_job(), Some(true));

    let limit = ForgeRateLimit {
        remaining: 1,
        limit: 60,
        reset_at: Timestamp::from_unix_seconds(0.0).unwrap(),
    };
    assert_eq!(forge.rate_limit(), None);
    forge.set_rate_limit(Some(limit));
    assert_eq!(forge.rate_limit(), Some(limit));
}

#[tokio::test]
async fn project_files_are_kept_by_repository_and_ref() {
    let forge = FakeForge::gitea();
    forge.set_project_file("acme/api@default", "image: xcode");
    assert_eq!(
        forge.project_file("acme/api", None).await.unwrap().unwrap(),
        b"image: xcode"
    );
    assert_eq!(forge.project_file("acme/api", Some("dev")).await.unwrap(), None);
    assert_eq!(
        forge.control().subjects(ForgeOperation::ProjectFile),
        ["acme/api@default", "acme/api@dev"]
    );
    forge.control().fail_next(ForgeOperation::ProjectFile, offline);
    assert!(forge.project_file("acme/api", None).await.is_err());
}

#[tokio::test]
async fn pipelines_logs_and_outcomes_are_scripted() {
    let forge = FakeForge::github();
    let now = Timestamp::from_unix_seconds(0.0).unwrap();
    let job = PipelineJob::new("7", "build", PipelineStepState::Running);
    assert_eq!(forge.pipeline_detail("kinhin-1", None).await.unwrap(), None);
    let pipeline = PipelineDetail::new(forge.id(), "CI", vec![job.clone()], now);
    forge.set_pipeline(Some(pipeline.clone()));
    assert_eq!(forge.pipeline_detail("kinhin-1", None).await.unwrap(), Some(pipeline));
    assert_eq!(
        forge.control().subjects(ForgeOperation::PipelineDetail),
        ["kinhin-1", "kinhin-1"]
    );

    let log = PipelineLog {
        text: "ok".to_owned(),
        scope: PipelineLogScope::Job,
        truncated: false,
        fetched_at: now.into(),
    };
    assert_eq!(forge.pipeline_log(&job, None).await.unwrap(), None);
    forge.set_log("7", log.clone());
    assert_eq!(forge.pipeline_log(&job, None).await.unwrap(), Some(log));

    let correlation = JobCorrelation {
        job_id: Some("7".to_owned()),
        ..JobCorrelation::default()
    };
    let outcome = JobOutcome {
        result: Some(JobResult::Success),
        ..JobOutcome::default()
    };
    assert_eq!(
        forge.job_outcome(&correlation).await.unwrap(),
        None,
        "a job nobody scripted is unknown"
    );
    forge.set_outcome("7", outcome.clone());
    assert_eq!(forge.job_outcome(&correlation).await.unwrap(), Some(outcome));
    assert_eq!(forge.job_outcome(&JobCorrelation::default()).await.unwrap(), None);
    assert_eq!(
        forge.control().count(ForgeOperation::JobOutcome),
        2,
        "no job id, no request"
    );

    for operation in [
        ForgeOperation::PipelineDetail,
        ForgeOperation::PipelineLog,
        ForgeOperation::JobOutcome,
    ] {
        forge.control().fail_always(operation, offline);
    }
    assert!(forge.pipeline_detail("kinhin-1", None).await.is_err());
    assert!(forge.pipeline_log(&job, None).await.is_err());
    assert!(forge.job_outcome(&correlation).await.is_err());
}

#[tokio::test]
async fn finished_jobs_are_found_by_instance_and_in_the_history() {
    let forge = FakeForge::gitea();
    let instance = InstanceNaming::default().existing_instance_id("kinhin-1").unwrap();
    let at = |seconds| Timestamp::from_unix_seconds(seconds).unwrap();
    let job = |seconds: Option<f64>| FinishedJob {
        correlation: JobCorrelation::default(),
        outcome: JobOutcome {
            completed_at: seconds.map(at),
            ..JobOutcome::default()
        },
    };
    assert_eq!(forge.job_outcome_of_instance(&instance).await.unwrap(), None);
    forge.set_outcome("kinhin-1", job(Some(5.0)).outcome);
    let found = forge.job_outcome_of_instance(&instance).await.unwrap();
    assert_eq!(found, Some(job(Some(5.0)).outcome));

    let history = forge.history().unwrap();
    assert_eq!(history.finished_jobs(at(0.0), 9).await.unwrap(), None);
    forge.set_history(Some(vec![job(Some(30.0)), job(Some(20.0)), job(None), job(Some(5.0))]));
    let all = history.finished_jobs(at(10.0), 9).await.unwrap().unwrap();
    assert_eq!(all, [job(Some(30.0)), job(Some(20.0)), job(None)], "none from before");
    assert_eq!(history.finished_jobs(at(10.0), 1).await.unwrap().unwrap(), all[..1]);

    for operation in [ForgeOperation::JobOutcomeOfInstance, ForgeOperation::FinishedJobs] {
        forge.control().fail_always(operation, offline);
    }
    assert!(forge.job_outcome_of_instance(&instance).await.is_err());
    assert!(history.finished_jobs(at(0.0), 9).await.is_err());
}
