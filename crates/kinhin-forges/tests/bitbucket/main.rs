//! Bitbucket against scripted servers: the paths, queries, headers and bodies of every request, and what comes of every
//! answer. The answers have the shapes of Atlassian's reference of the REST API, version 2.0.
#![cfg(test)]

mod client;
mod connect;
mod guest_jobs;
mod history;
mod jobs;
mod pipeline;
mod runners;
#[path = "../support/mod.rs"]
mod support;

use std::sync::{Arc, Mutex};

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::bitbucket::{BitbucketClient, BitbucketCredentials, BitbucketForge, BitbucketSettings};
use wiremock::MockServer;

use support::{Rig, Route, owned, requests, route, server};

const TOKEN: &str = "bb0123456789abcdef";
const WORKSPACE: Route = (
    "GET /2.0/workspaces/acme",
    200,
    r#"{"uuid":"{ws}","slug":"acme","type":"workspace"}"#,
);
const REPOSITORY: Route = (
    "GET /2.0/repositories/acme/api",
    200,
    r#"{"uuid":"{repo}","full_name":"acme/api","type":"repository"}"#,
);
const NONE: &str = r#"{"pagelen":100,"values":[]}"#;
/// The runners of the workspace, and those of the repository.
const SHARED_RUNNERS: &str = "/2.0/workspaces/acme/pipelines-config/runners";
const RUNNERS: &str = "GET /2.0/repositories/acme/api/pipelines-config/runners";
const ONE_RUNNER: &str = r#"{"values":[
    {"uuid":"{r-1}","name":"kinhin-1","labels":["self.hosted","macos"],"state":{"status":"ONLINE"}}]}"#;
const PIPELINES: &str = "GET /2.0/repositories/acme/api/pipelines/";
const STEPS: &str = "GET /2.0/repositories/acme/api/pipelines/%7Bp1%7D/steps";
const FILE: &str = "GET /2.0/repositories/acme/api/src/abc123/bitbucket-pipelines.yml";
/// One pipeline that is under way at the commit `abc123`, and one that is over.
const ACTIVE: &str = r#"{"values":[
    {"uuid":"{p1}","build_number":9,"created_on":"2026-10-02T09:59:00.123456+00:00",
     "repository":{"full_name":"acme/api"},"state":{"name":"IN_PROGRESS","stage":{"name":"RUNNING"}},
     "target":{"type":"pipeline_ref_target","ref_type":"branch","ref_name":"main","commit":{"hash":"abc123"}}},
    {"uuid":"{p0}","build_number":8,"state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}}}]}"#;
const PIPELINES_FILE: &str = "
image: node:20
definitions:
  steps:
    - step: &lint
        name: Lint
        runs-on: [self.hosted, macos]
        script: [npm run lint]
pipelines:
  default:
    - step: *lint
    - parallel:
        - step:
            name: Unit tests
            runs-on: [self.hosted, macos]
            script: [npm test]
        - step:
            name: Cloud tests
            script: [npm run cloud]
    - step:
        name: Deploy
        runs-on: self.hosted
        script: [./deploy.sh]
";

impl Rig {
    /// A client for `scope` on a server at `address`.
    fn client(&self, scope: &str, address: &str) -> BitbucketClient {
        let credentials = BitbucketCredentials::new(Secret::new(TOKEN.to_owned()), scope, Some(address));
        BitbucketClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials.unwrap()).unwrap()
    }
}

fn settings(labels: &[&str], pool_labels: &[&str]) -> BitbucketSettings {
    BitbucketSettings {
        account: AccountName::new("bb").unwrap(),
        labels: owned(labels),
        pool_labels: owned(pool_labels),
    }
}

/// A forge whose requests to connect are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: BitbucketForge,
    /// What comes before the answers that it was made with.
    now: Arc<Mutex<Vec<Route>>>,
    while_connecting: usize,
}

impl Connected {
    /// The server answers everything but the look at the scope from `table`.
    async fn new(scope: &str, table: &'static [Route]) -> Self {
        let now = Arc::<Mutex<Vec<Route>>>::default();
        let latest = Arc::clone(&now);
        let server = server(move |request| {
            let latest = latest.lock().unwrap().clone();
            let routes = [&*latest, table, &[WORKSPACE, REPOSITORY]].concat();
            route(&routes, request)
        })
        .await;
        let rig = Rig::new();
        let client = rig.client(scope, &server.uri());
        let forge = BitbucketForge::connect(client, settings(&["kinhin"], &["kinhin-docker", "macos"])).await;
        let while_connecting = requests(&server).await.len();
        Self {
            rig,
            server,
            forge: forge.unwrap(),
            now,
            while_connecting,
        }
    }

    /// Answers `request` differently from now on.
    fn answer(&self, request: &'static str, status: u16, body: &'static str) {
        self.now.lock().unwrap().insert(0, (request, status, body));
    }

    /// The requests since it connected.
    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await.split_off(self.while_connecting)
    }

    /// Those that are not only for reading.
    async fn changes(&self) -> Vec<String> {
        let mut asked = self.requests().await;
        asked.retain(|request| !request.starts_with("GET"));
        asked
    }

    /// The body of the change number `index`.
    async fn body(&self, index: usize) -> String {
        let received = self.server.received_requests().await.unwrap();
        let change = received
            .iter()
            .filter(|request| request.method.as_str() == "POST")
            .nth(index);
        String::from_utf8(change.unwrap().body.clone()).unwrap()
    }
}
