//! The runners of the scope.

use kinhin_domain::Secret;
use reqwest::Method;

use super::{FORGE, GitLabClient};
use crate::Error;
use crate::gitlab::models::{CreatedRunner, JobState, NewRunner, Owner, Runner, Scope};
use crate::http::{Call, MAX_RESPONSE_BYTES};
use crate::json::decode;

impl GitLabClient {
    /// Creates a runner that only takes jobs whose tags are all in `tags`, and returns the token it runs with. GitLab
    /// never shows it again.
    pub(in crate::gitlab) async fn create_runner(
        &self,
        scope: &Scope,
        name: &str,
        tags: &[String],
    ) -> Result<Secret<String>, Error> {
        let runner = NewRunner {
            description: name,
            tag_list: tags,
            run_untagged: false,
            owner: match scope {
                Scope::Project(project) => Owner::ProjectType { project_id: project.id },
                Scope::Group(id) => Owner::GroupType { group_id: *id },
            },
        };
        // A struct of texts and numbers can always be written.
        let json = serde_json::to_string(&runner).unwrap_or_default();
        let call = Call::new(Method::POST, self.url("/user/runners"), MAX_RESPONSE_BYTES);
        let created = self.send(call.with_json(json)).await;
        // Also after a failure: it may have come after GitLab made the runner.
        self.forget_runners();
        let created: CreatedRunner = decode(FORGE, "created runner", &created?.body)?;
        self.services().redactor.register_registration_secret(&created.token);
        Ok(Secret::new(created.token))
    }

    /// The runners that belong to the scope itself, at most three seconds old.
    pub(in crate::gitlab) async fn runners(&self, scope: &Scope) -> Result<Vec<Runner>, Error> {
        let path = match scope {
            Scope::Project(project) => format!("/projects/{}/runners?type=project_type", project.id),
            Scope::Group(id) => format!("/groups/{id}/runners?type=group_type"),
        };
        let clock = &*self.services().clock;
        self.runners.get(clock, self.paged("runners", &path)).await
    }

    /// Has the next [`runners`](Self::runners) ask GitLab.
    pub(in crate::gitlab) fn forget_runners(&self) {
        self.runners.invalidate();
    }

    pub(in crate::gitlab) async fn delete_runner(&self, id: i64) -> Result<(), Error> {
        let url = self.url(&format!("/runners/{id}"));
        let deleted = self.send(Call::new(Method::DELETE, url, MAX_RESPONSE_BYTES)).await;
        self.forget_runners();
        deleted.map(drop)
    }

    /// Whether the runner `id` was given a job, and every job it was given is over.
    pub(in crate::gitlab) async fn has_finished(&self, id: i64) -> Result<bool, Error> {
        let path = format!("/runners/{id}/jobs?order_by=id&sort=desc");
        let jobs: Vec<JobState> = self.get("runner jobs", &path).await?;
        Ok(!jobs.is_empty() && jobs.iter().all(JobState::is_finished))
    }
}
