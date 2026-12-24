//! The scope's tasks: the jobs a runner has, or had. Servers before Gitea 1.25 have no better list.

use std::collections::BTreeSet;

use super::{FORGE, GiteaClient, PAGE_SIZE};
use crate::Error;
use crate::gitea::models::{GiteaTask, TaskPage};
use crate::json::decode;

/// How many pages a walk over tasks or finished jobs reads. A running task is near the top however long the history is.
pub(super) const MAX_PAGES: u32 = 4;

impl GiteaClient {
    /// The tasks that wait for a runner.
    pub(in crate::gitea) async fn queued_tasks(&self) -> Result<Vec<GiteaTask>, Error> {
        self.tasks_with_status("waiting").await
    }

    /// The tasks that run now.
    pub(in crate::gitea) async fn running_tasks(&self) -> Result<Vec<GiteaTask>, Error> {
        self.tasks_with_status("running").await
    }

    /// Forgejo 11 to 14 and Gitea 1.23 to 1.24 ignore the status in the query and answer every task the scope ever had, so
    /// it is checked here too. A task without a status is kept.
    async fn tasks_with_status(&self, status: &str) -> Result<Vec<GiteaTask>, Error> {
        let mut found = Vec::new();
        let mut seen = BTreeSet::new();
        for page in 1..=MAX_PAGES {
            let batch = self.task_page(Some(status), page).await?;
            let mut matches: Vec<_> = batch.tasks;
            matches.retain(|task| task.status.as_deref().is_none_or(|own| own == status));
            // A page that holds other tasks too has reached the history: only finished tasks follow.
            let is_last = batch.entries < PAGE_SIZE || matches.len() < batch.entries;
            // Pages shift while running tasks are touched, so one can be on two of them.
            matches.retain(|task| task.id.is_none_or(|id| seen.insert(id)));
            found.append(&mut matches);
            if is_last {
                break;
            }
        }
        Ok(found)
    }

    /// How many tasks are not finished, at least: the walk stops at the first page that has one. It is all a server without
    /// a runner list says about who is busy. A task without a status counts, because keeping an instance too long costs
    /// less than deleting one in the middle of a job.
    pub(in crate::gitea) async fn active_task_count(&self) -> Result<usize, Error> {
        for page in 1..=MAX_PAGES {
            let batch = self.task_page(Some("running"), page).await?;
            let active = batch.tasks.iter().filter(|task| !task.is_finished()).count();
            if active > 0 || batch.entries < PAGE_SIZE {
                return Ok(active);
            }
        }
        Ok(0)
    }

    /// One task by its id, finished or not, from the two most recent pages: the API has no request for a single one.
    pub(in crate::gitea) async fn task(&self, id: i64) -> Result<Option<GiteaTask>, Error> {
        for page in 1..=2 {
            let batch = self.task_page(None, page).await?;
            if let Some(task) = batch.tasks.into_iter().find(|task| task.id == Some(id)) {
                return Ok(Some(task));
            }
            if batch.entries < PAGE_SIZE {
                break;
            }
        }
        Ok(None)
    }

    async fn task_page(&self, status: Option<&str>, page: u32) -> Result<TaskPage, Error> {
        let filter = status.map(|status| format!("status={status}&")).unwrap_or_default();
        let query = format!("{filter}page={page}&limit={PAGE_SIZE}");
        let body = self.get(&format!("{}/tasks", self.actions), Some(&query)).await?;
        decode(FORGE, "tasks", &body)
    }
}
