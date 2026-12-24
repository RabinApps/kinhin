//! Runners whose token is revoked before their job, so that the fleet deletes them.

use std::collections::BTreeSet;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeRunner};

use crate::Connected;
use crate::support::owned;

const JOBS: &str = "GET /api/v4/runners/1/jobs?order_by=id&sort=desc";
const DELETE: &str = "DELETE /api/v4/runners/1";

/// What the server says next: the runner's jobs and the status of a delete.
type Answers = Arc<Mutex<(&'static str, u16)>>;

async fn connected() -> (Connected, Answers) {
    let answers = Answers::new(Mutex::new(("[]", 204)));
    let given = Arc::clone(&answers);
    let connected = Connected::new("acme/api", &[], move |request| {
        let (jobs, deleted) = *given.lock().unwrap();
        match request {
            JOBS => (200, jobs.to_owned()),
            DELETE => (deleted, String::new()),
            _ => (404, String::new()),
        }
    })
    .await;
    (connected, answers)
}

fn runner(id: &str, online: bool) -> ForgeRunner {
    ForgeRunner {
        online,
        ..ForgeRunner::online(id, format!("kinhin-{id}"), false)
    }
}

// GitLabForgeTests.testAStrictRunnerIsDeletedByIDOnceItsJobsAreFinished
#[tokio::test]
async fn a_runner_goes_once_all_its_jobs_are_over() {
    let (connected, answers) = connected().await;
    let forge = &connected.forge;
    let runners = [runner("1", true)];
    let names = owned(&["kinhin-1", "kinhin-2"]);
    for jobs in [
        "[]",
        r#"[{"status":"running"}]"#,
        // Its after_script runs.
        r#"[{"status":"canceling"},{"status":"success"}]"#,
    ] {
        *answers.lock().unwrap() = (jobs, 204);
        assert_eq!(
            forge.retire_single_job_runners(&runners).await,
            BTreeSet::new(),
            "{jobs}"
        );
        connected.rig.clock.advance(Duration::from_secs(10));
    }
    assert_eq!(forge.runners_reported_finished(&names).await, BTreeSet::new());
    assert_eq!(connected.requests().await, [JOBS; 3]);

    *answers.lock().unwrap() = (r#"[{"status":"failed"}]"#, 204);
    let gone = BTreeSet::from(["1".to_owned()]);
    assert_eq!(forge.retire_single_job_runners(&runners).await, gone);
    // A list from before the delete can still hold it.
    assert_eq!(forge.retire_single_job_runners(&runners).await, gone);
    assert_eq!(connected.requests().await, [JOBS, JOBS, JOBS, JOBS, DELETE]);
    let finished = forge.runners_reported_finished(&names).await;
    assert_eq!(finished, BTreeSet::from(["kinhin-1".to_owned()]));
}

#[tokio::test]
async fn a_runner_is_not_asked_about_too_often() {
    let (connected, answers) = connected().await;
    let forge = &connected.forge;
    let runners = [runner("1", true), runner("2", false), runner("x", true)];
    forge.retire_single_job_runners(&runners).await;
    connected.rig.clock.advance(Duration::from_millis(9_999));
    forge.retire_single_job_runners(&runners).await;
    assert_eq!(connected.requests().await, [JOBS]);

    // A delete that fails is tried again; one that finds nothing is as good as done.
    *answers.lock().unwrap() = (r#"[{"status":"success"}]"#, 403);
    connected.rig.clock.advance(Duration::from_millis(1));
    assert_eq!(forge.retire_single_job_runners(&runners).await, BTreeSet::new());
    let log = connected.rig.log();
    let warning = log.last().unwrap();
    assert!(
        warning.contains(" work: could not retire runner kinhin-1: "),
        "{warning}"
    );
    answers.lock().unwrap().1 = 404;
    connected.rig.clock.advance(Duration::from_secs(10));
    assert_eq!(forge.retire_single_job_runners(&runners).await.len(), 1);

    // So is one whose jobs cannot be read.
    let runners = [runner("3", true)];
    assert_eq!(forge.retire_single_job_runners(&runners).await, BTreeSet::new());
}
