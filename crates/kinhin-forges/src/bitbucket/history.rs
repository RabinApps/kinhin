//! The steps that finished a while ago. Ported from `BitbucketForge.swift`.

use async_trait::async_trait;
use kinhin_domain::{FinishedJob, FinishedJobsForge, ForgeError, Timestamp};

use super::BitbucketForge;

#[async_trait]
impl FinishedJobsForge for BitbucketForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        Ok(Some(self.client().finished(since, limit).await?))
    }
}
