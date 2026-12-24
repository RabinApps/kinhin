//! GitLab against scripted servers: the paths, queries, headers and pages of every request, and what comes of every
//! answer.
#![cfg(test)]

mod client;
mod connect;
mod forge;
mod history;
mod jobs;
mod pipeline;
mod repositories;
mod strict;
#[path = "../support/mod.rs"]
mod support;

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::gitlab::{GitLabClient, GitLabCredentials, GitLabForge, GitLabSettings};
use wiremock::MockServer;

use support::{Rig, Route, owned, requests, route, server};

const TOKEN: &str = "glpat-0123456789abcdef0123";

/// The project `acme/api`, whose id is 7.
const PROJECT: &str = r#"{"id":7,"path_with_namespace":"acme/api"}"#;

impl Rig {
    /// A client of `scope` on a GitLab at `instance`.
    fn client(&self, scope: &str, instance: &str) -> GitLabClient {
        let token = Secret::new(TOKEN.to_owned());
        let credentials =
            GitLabCredentials::new(token, scope, Some(instance), false, &*self.services.redactor).unwrap();
        GitLabClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials).unwrap()
    }
}

/// A forge connected to a server, whose requests for that are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: GitLabForge,
    while_connecting: usize,
}

impl Connected {
    /// Connects to `acme/api`, a project, or to `acme`, a group with the id 3, on a server that answers everything else
    /// as `answer` says.
    async fn new(
        scope: &str,
        pool_labels: &[&str],
        answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static,
    ) -> Self {
        let server = server(move |request| match request {
            "GET /api/v4/projects/acme%2Fapi" => (200, PROJECT.to_owned()),
            "GET /api/v4/groups/acme" => (200, r#"{"id":3,"full_path":"acme"}"#.to_owned()),
            // A group is not among the projects.
            "GET /api/v4/projects/acme" | "GET /api/v4/version" | "GET /api/v4/personal_access_tokens/self" => {
                (404, String::new())
            }
            _ => answer(request),
        })
        .await;
        let rig = Rig::new();
        let client = rig.client(scope, &server.uri());
        let forge = GitLabForge::connect(client, settings(pool_labels)).await.unwrap();
        let while_connecting = requests(&server).await.len();
        Self {
            rig,
            server,
            forge,
            while_connecting,
        }
    }

    /// The same for `acme/api`, which answers from a table.
    async fn project(table: &'static [Route]) -> Self {
        Self::new("acme/api", &[], move |request| route(table, request)).await
    }

    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await.split_off(self.while_connecting)
    }
}

fn settings(pool_labels: &[&str]) -> GitLabSettings {
    GitLabSettings {
        account: AccountName::new("work").unwrap(),
        labels: owned(&["self-hosted", "macos"]),
        pool_labels: owned(pool_labels),
    }
}
