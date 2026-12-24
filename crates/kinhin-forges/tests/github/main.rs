//! GitHub against scripted servers, whose answers have the shape of the examples in GitHub's REST documentation. No
//! test sends anything to GitHub itself.
#![cfg(test)]

mod client;
mod connect;
mod forge;
mod history;
mod logs;
mod pipeline;
mod queue_actions;
mod repositories;
mod scale_sets;
#[path = "../support/mod.rs"]
mod support;

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::github::{GitHubClient, GitHubCredentials, GitHubForge, GitHubSettings};
use wiremock::MockServer;

use support::{Rig, Route, owned, requests, route, server};

const TOKEN: &str = "ghp_0123456789abcdef0123456789abcdef0123";

impl Rig {
    /// A client of `scope` on the Enterprise Server at `instance`.
    fn client(&self, scope: &str, instance: &str) -> GitHubClient {
        self.client_with(TOKEN, scope, instance).unwrap()
    }

    fn client_with(&self, token: &str, scope: &str, instance: &str) -> Result<GitHubClient, kinhin_forges::Error> {
        let token = Secret::new(token.to_owned());
        let redactor = &*self.services.redactor;
        let credentials = GitHubCredentials::new(token, scope, Some(instance), false, redactor).unwrap();
        GitHubClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials)
    }
}

/// A forge for `scope`, and the server it is on.
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: GitHubForge,
}

impl Connected {
    async fn new(scope: &str, answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static) -> Self {
        let server = server(answer).await;
        let rig = Rig::new();
        let forge = GitHubForge::new(rig.client(scope, &server.uri()), settings());
        Self { rig, server, forge }
    }

    /// The same for `acme/web`, with the answers from a table.
    async fn repository(table: &'static [Route]) -> Self {
        Self::new("acme/web", move |request| route(table, request)).await
    }

    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await
    }
}

fn settings() -> GitHubSettings {
    GitHubSettings {
        account: AccountName::new("work").unwrap(),
        labels: owned(&["self-hosted", "macOS"]),
        served_labels: Vec::new(),
    }
}

/// `GET /api/v3/repos/acme/web<rest>`
fn web(rest: &str) -> String {
    format!("GET /api/v3/repos/acme/web{rest}")
}

/// The request for the runs of `acme/web` with a status.
fn runs(status: &str) -> String {
    web(&format!("/actions/runs?status={status}&per_page=100&page=1"))
}

/// The request for the jobs of a run of `acme/web`.
fn jobs(run: u32) -> String {
    web(&format!("/actions/runs/{run}/jobs?per_page=100&page=1"))
}

/// A run as `GET /repos/{owner}/{repo}/actions/runs` lists it.
fn run(id: u32, repository: &str, head: &str) -> String {
    format!(
        r#"{{"id":{id},"name":"Build","head_branch":"main","head_sha":"acb5820ced","status":"queued","conclusion":null,
            "repository":{{"id":1,"full_name":"{repository}"}},"head_repository":{{"id":2,"full_name":"{head}"}}}}"#
    )
}

fn run_list(runs: &[String]) -> String {
    format!(
        r#"{{"total_count":{},"workflow_runs":[{}]}}"#,
        runs.len(),
        runs.join(",")
    )
}

/// A job as `GET /repos/{owner}/{repo}/actions/runs/{id}/jobs` lists it.
fn job(id: u32, status: &str, labels: &str, runner: &str) -> String {
    format!(
        r#"{{"id":{id},"run_id":29679449,"status":"{status}","conclusion":null,"name":"job-{id}",
            "created_at":"2026-12-24T12:00:00Z","started_at":"2026-12-24T12:00:05Z","completed_at":null,
            "html_url":"https://github.com/acme/web/runs/{id}","workflow_name":"CI","run_attempt":2,
            "labels":[{labels}],"runner_name":{runner},
            "steps":[{{"name":"Second","status":"queued","conclusion":null,"number":2}},
                     {{"name":"First","status":"completed","conclusion":"success","number":1,
                       "started_at":"2026-12-24T12:00:05.000Z","completed_at":"2026-12-24T12:00:07.000Z"}}]}}"#
    )
}

fn job_list(jobs: &[String]) -> String {
    format!(r#"{{"total_count":{},"jobs":[{}]}}"#, jobs.len(), jobs.join(","))
}

const MINE: &str = r#""self-hosted","macOS""#;
