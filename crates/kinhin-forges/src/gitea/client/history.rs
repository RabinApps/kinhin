//! The jobs that went well a while ago. Ported from `GiteaClient+History.swift`.
//!
//! Only Gitea from 1.25 lists them with their times. The lists of Forgejo have the times of the run, or none.

use std::collections::BTreeSet;

use kinhin_domain::{FinishedJob, Timestamp};
use reqwest::Method;
use serde::Deserialize;

use super::{FORGE, GiteaClient, PAGE_SIZE};
use crate::Error;
use crate::gitea::GiteaServer;
use crate::gitea::models::PassedJob;
use crate::history::{is_since, newest};
use crate::http::{Call, MAX_RESPONSE_BYTES};
use crate::json::decode;

/// The most pages that are read.
const MAX_PAGES: usize = 10;

#[derive(Deserialize)]
struct Page {
    total_count: Option<usize>,
    jobs: Vec<PassedJob>,
}

impl GiteaClient {
    /// The jobs of the scope that went well and ended at `since` or later, the newest first, at most `limit`. `None` when
    /// the server cannot say.
    pub(in crate::gitea) async fn finished_jobs(
        &self,
        since: Timestamp,
        limit: usize,
    ) -> Result<Option<Vec<FinishedJob>>, Error> {
        if self.credentials.server == GiteaServer::Forgejo {
            return Ok(None);
        }
        match self.walk_passed_jobs(since, limit).await {
            Err(Error::NotFound { .. }) => Ok(None),
            found => Ok(Some(newest(found?, since, limit))),
        }
    }

    async fn walk_passed_jobs(&self, since: Timestamp, limit: usize) -> Result<Vec<FinishedJob>, Error> {
        let Page { total_count, jobs } = self.passed_page(1).await?;
        let size = jobs.len();
        let id = |job: Option<&PassedJob>| job.and_then(|job| job.id);
        // Gitea before 1.27 does not know the order it is asked for, and has the newest ones on the last page.
        let is_newest_first = id(jobs.first()) > id(jobs.last());
        let mut seen = BTreeSet::new();
        let mut collect = |jobs: Vec<PassedJob>| -> Vec<_> {
            let jobs = jobs.into_iter().filter(|job| seen.insert(job.id));
            let jobs = jobs.filter_map(|job| job.into_finished(self.credentials.repository()));
            jobs.filter(|job| is_since(job, since)).collect()
        };
        let mut found = collect(jobs);
        let last = total_count.unwrap_or(size).div_ceil(size.max(1));
        let pages: Vec<_> = if !is_newest_first {
            (2..=last).rev().take(MAX_PAGES - 1).collect()
        } else if found.is_empty() {
            Vec::new()
        } else {
            (2..=last.min(MAX_PAGES)).collect()
        };
        for page in pages {
            if found.len() >= limit {
                break;
            }
            let recent = collect(self.passed_page(page).await?.jobs);
            if recent.is_empty() {
                // Those on the pages further on are older still.
                break;
            }
            found.extend(recent);
        }
        Ok(found)
    }

    async fn passed_page(&self, page: usize) -> Result<Page, Error> {
        let query = format!("status=success&page={page}&limit={PAGE_SIZE}&sort=id&order=desc");
        let url = self.url(&format!("{}/jobs", self.actions), Some(&query));
        let answer = self
            .transport
            .call(Call::new(Method::GET, url, MAX_RESPONSE_BYTES))
            .await?;
        let mut page: Page = decode(FORGE, "jobs", &answer.body)?;
        page.total_count = page.total_count.or_else(|| {
            let total = answer.headers.get("x-total-count");
            total
                .and_then(|total| total.to_str().ok())
                .and_then(|total| total.parse().ok())
        });
        Ok(page)
    }
}
