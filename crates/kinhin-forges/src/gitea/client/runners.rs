//! The runners of the scope.

use std::collections::BTreeSet;

use reqwest::Method;
use serde::Deserialize;

use super::{FORGE, GiteaClient, PAGE_SIZE};
use crate::Error;
use crate::gitea::models::GiteaRunner;
use crate::http::{MAX_RESPONSE_BYTES, pagination};
use crate::json::decode;

#[derive(Deserialize)]
struct RunnerPage {
    total_count: i64,
    runners: Vec<GiteaRunner>,
}

impl GiteaClient {
    /// Every runner. The server pages the list, and the exit watch reads "not listed" as "gone", so one page is not
    /// enough.
    pub(in crate::gitea) async fn list_runners(&self) -> Result<Vec<GiteaRunner>, Error> {
        let mut runners: Vec<GiteaRunner> = Vec::new();
        let mut seen = BTreeSet::new();
        for page in pagination::PAGES {
            let query = format!("page={page}&limit={PAGE_SIZE}");
            let body = self.get(&format!("{}/runners", self.actions), Some(&query)).await?;
            // Some releases answer a bare array, which names no total: a short page is the last one.
            let (batch, total) = match decode::<RunnerPage>(FORGE, "runners", &body) {
                Ok(page) => (page.runners, Some(page.total_count)),
                Err(_) => (decode(FORGE, "runners", &body)?, None),
            };
            let is_short = batch.len() < PAGE_SIZE;
            let known = runners.len();
            runners.extend(batch.into_iter().filter(|runner| seen.insert(runner.id)));
            let is_complete = total.map_or(is_short, |total| {
                usize::try_from(total).unwrap_or_default() <= runners.len()
            });
            if is_complete || runners.len() == known {
                break;
            }
        }
        Ok(runners)
    }

    pub(in crate::gitea) async fn delete_runner(&self, id: i64) -> Result<(), Error> {
        let path = format!("{}/runners/{id}", self.actions);
        let _body = self.send(Method::DELETE, &path, None, MAX_RESPONSE_BYTES).await?;
        Ok(())
    }
}
