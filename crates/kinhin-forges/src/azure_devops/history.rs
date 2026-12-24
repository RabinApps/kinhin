//! The jobs of the pool that finished a while ago. Ported from `AzureDevOpsForge+History.swift`.

use async_trait::async_trait;
use kinhin_domain::{FinishedJob, FinishedJobsForge, ForgeError, JobCorrelation, Timestamp};

use super::AzureDevOpsForge;
use super::models::JobRequest;
use crate::Error;
use crate::history::newest;

/// How many finished jobs are asked for. The list has no filter by time, and Azure keeps only the newest ones in it.
const FEWEST: usize = 100;
const MOST: usize = 200;

#[async_trait]
impl FinishedJobsForge for AzureDevOpsForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        let requests = match self
            .client
            .recent_requests(self.pool.id, limit.clamp(FEWEST, MOST))
            .await
        {
            Err(Error::NotFound { .. }) => return Ok(None),
            requests => requests?,
        };
        let ours = requests.iter().filter(|request| self.is_ours(request));
        Ok(Some(newest(ours.filter_map(finished), since, limit)))
    }
}

/// `request` when Azure says how it went and when.
fn finished(request: &JobRequest) -> Option<FinishedJob> {
    let outcome = request.outcome();
    outcome.result?;
    outcome.started_at?;
    Some(FinishedJob {
        correlation: JobCorrelation {
            completed_at: outcome.completed_at,
            ..request.correlation()
        },
        outcome,
    })
}
