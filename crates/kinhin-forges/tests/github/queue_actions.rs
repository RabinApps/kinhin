//! Requeue and skip.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_domain::{Forge as _, QueueActionsForge as _};

use crate::{Connected, MINE, job, job_list, jobs, run, run_list, runs, web};

/// `acme/web` with the queued runs 1, 2 and 3, of which 2 already has a running job and 3 is not the fleet's, and with
/// the run 4, which runs. A cancelled run stops after `looks` looks.
async fn queue(looks: usize, refused: &'static str) -> Connected {
    let seen = AtomicUsize::new(0);
    Connected::new("acme/web", move |request| {
        let of = |id| run(id, "acme/web", "acme/web");
        let body = match request {
            _ if !refused.is_empty() && request.ends_with(refused) => return (409, "no".to_owned()),
            _ if request.starts_with("POST") => return (202, "{}".to_owned()),
            _ if request == runs("queued") => run_list(&[of(1), of(2), of(3)]),
            _ if request == runs("in_progress") => run_list(&[of(4)]),
            _ if request == jobs(1) => job_list(&[job(10, "queued", MINE, "null"), job(11, "queued", MINE, "null")]),
            _ if request == jobs(3) => job_list(&[job(30, "queued", r#""ubuntu""#, "null")]),
            _ if request.contains("/jobs?") => {
                job_list(&[job(20, "queued", MINE, "null"), job(21, "in_progress", MINE, "null")])
            }
            _ if seen.fetch_add(1, Ordering::Relaxed) < looks => r#"{"id":1,"status":"in_progress"}"#.to_owned(),
            _ => r#"{"id":1,"status":"completed"}"#.to_owned(),
        };
        (200, body)
    })
    .await
}

/// The requests after the queue was read: the two lists of runs, the jobs of the four runs, the queue again and the
/// jobs of the runs 1 and 2.
async fn actions(connected: &Connected) -> Vec<String> {
    let requests = connected.requests().await;
    let actions = requests
        .iter()
        .filter(|line| line.starts_with("POST") || line.ends_with("/runs/1"));
    actions.cloned().collect()
}

fn post(rest: &str) -> String {
    format!("POST /api/v3/repos/acme/web/actions/runs/1{rest}")
}

// GitHubQueueActionTests: a run with a running job is left alone, and a rerun waits until the run stopped
#[tokio::test]
async fn a_waiting_run_is_cancelled_and_starts_over() {
    let connected = queue(2, "").await;
    connected
        .forge
        .queue_actions()
        .unwrap()
        .requeue_queued_jobs()
        .await
        .unwrap();
    let look = web("/actions/runs/1");
    assert_eq!(
        actions(&connected).await,
        [post("/cancel"), look.clone(), look.clone(), look, post("/rerun")]
    );
    assert_eq!(connected.rig.pauses(), [Duration::from_secs(2); 2]);

    let connected = queue(0, "").await;
    connected.forge.skip_queued_jobs().await.unwrap();
    assert_eq!(actions(&connected).await, [post("/cancel")]);
}

// GitHubQueueActionTests, a run that never stops, and a refusal
#[tokio::test]
async fn a_run_that_cannot_start_over_is_reported() {
    let connected = queue(usize::MAX, "").await;
    let error = connected.forge.requeue_queued_jobs().await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("GitHub is still cancelling workflow run 1,"),
        "{error}"
    );
    assert_eq!(connected.rig.pauses().len(), 30);
    for refused in ["/cancel", "/rerun"] {
        let connected = queue(0, refused).await;
        let error = connected.forge.requeue_queued_jobs().await.unwrap_err();
        assert_eq!(error.to_string(), "GitHub HTTP 409: no", "{refused}");
    }
}

#[tokio::test]
async fn an_empty_queue_needs_no_action() {
    let connected = Connected::new("acme/web", |_| (200, run_list(&[]))).await;
    connected.forge.skip_queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await.len(), 2);
}
