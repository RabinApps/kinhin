//! Taking runs out of the queue. Ported from `GitHubClient+QueueActions.swift`.

use std::collections::BTreeSet;
use std::time::Duration;

use futures_util::stream::{self, StreamExt as _};
use reqwest::Method;

use super::{GitHubClient, PARALLEL_READS};
use crate::Error;
use crate::github::models::{Job, PAGE_SIZE, Run, RunState};

/// How often a cancelled run is looked at until it has stopped.
const POLLS: usize = 30;
/// The pause after each look.
const POLL_INTERVAL: Duration = Duration::from_secs(2);

/// What becomes of a run in the queue.
#[derive(Clone, Copy)]
pub(in crate::github) enum QueueAction {
    /// It starts over, with new jobs.
    Requeue,
    /// It does not run. GitHub can skip no run, so it is cancelled.
    Skip,
}

impl GitHubClient {
    /// Does `action` to each run of `ids` in which nothing runs yet, and leaves the others alone: to cancel a run also
    /// stops the jobs that run. A job can still start after the look at its run, because GitHub cannot cancel only a
    /// run that waits.
    ///
    /// A run that fails does not stop the others: they would stay cancelled. The first failure is the one returned.
    pub(in crate::github) async fn act_on_queued(&self, action: QueueAction, ids: &BTreeSet<i64>) -> Result<(), Error> {
        if ids.is_empty() {
            return Ok(());
        }
        let queued = self.runs("queued", PAGE_SIZE).await?;
        let actions: Vec<_> = queued
            .iter()
            .filter(|run| ids.contains(&run.id))
            .map(|run| self.act_on(action, run))
            .collect();
        let done: Vec<_> = stream::iter(actions).buffered(PARALLEL_READS).collect().await;
        done.into_iter().collect()
    }

    async fn act_on(&self, action: QueueAction, run: &Run) -> Result<(), Error> {
        if self.run_jobs(run).await?.iter().any(Job::is_running) {
            return Ok(());
        }
        let path = format!("/repos/{}/actions/runs/{}", run.read_from, run.id);
        self.send(Method::POST, &format!("{path}/cancel")).await?;
        if matches!(action, QueueAction::Requeue) {
            // GitHub starts no run over that has not stopped.
            self.wait_until_stopped(run.id, &path).await?;
            self.send(Method::POST, &format!("{path}/rerun")).await?;
        }
        Ok(())
    }

    async fn wait_until_stopped(&self, id: i64, path: &str) -> Result<(), Error> {
        for _ in 0..POLLS {
            if self.get::<RunState>("workflow run", path).await?.status == "completed" {
                return Ok(());
            }
            self.services().pacer.pause(POLL_INTERVAL).await;
        }
        Err(Error::StillCancelling(id))
    }
}
