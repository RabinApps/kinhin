//! Buildkite against scripted servers: the paths, queries, headers and pages of every request, and what comes of every
//! answer.
#![cfg(test)]

mod acquisition;
mod client;
mod connect;
mod forge;
mod history;
mod pipeline;
#[path = "../support/mod.rs"]
mod support;

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::buildkite::{
    BuildkiteClient, BuildkiteCredentials, BuildkiteForge, BuildkiteSettings, EngineProcess,
};
use wiremock::MockServer;

use support::{Rig, Route, owned, requests, route, server};

const TOKEN: &str = "bkua_0123456789abcdef0123";

/// What an account needs to connect. The cluster `Mac Fleet` has the id `c-1`.
const ACCOUNT: &[Route] = &[
    (
        "GET /v2/access-token",
        200,
        r#"{"uuid":"u","scopes":["read_agents","write_agents","read_builds","read_clusters","write_clusters"]}"#,
    ),
    (
        "GET /v2/organizations/acme/clusters",
        200,
        r#"[{"id":"c-0","name":"Default"},{"id":"c-1","name":"Mac Fleet","default_queue_id":"q-2"}]"#,
    ),
    (
        "GET /v2/organizations/acme/clusters/c-1/queues",
        200,
        r#"[{"id":"q-1","key":"kinhin"},{"id":"q-2","key":"mac"}]"#,
    ),
    ("GET /v2/organizations/acme/clusters/c-1/tokens", 200, "[]"),
    (
        "POST /v2/organizations/acme/clusters/c-1/tokens",
        201,
        r#"{"id":"t-9","description":"x","token":"bkct_0123456789abcdef"}"#,
    ),
];

impl Rig {
    /// A client of `scope` on a server at `address`.
    fn client(&self, scope: &str, address: &str) -> BuildkiteClient {
        let token = Secret::new(TOKEN.to_owned());
        let credentials = BuildkiteCredentials::new(token, scope, Some(address)).unwrap();
        BuildkiteClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials).unwrap()
    }
}

/// A forge connected to a server, whose requests for that are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: BuildkiteForge,
    while_connecting: usize,
}

impl Connected {
    /// Connects to `acme/Mac Fleet` on a server that answers everything else from `table`.
    async fn new(labels: &[&str], table: &'static [Route]) -> Self {
        Self::with(settings(labels), table).await
    }

    async fn with(settings: BuildkiteSettings, table: &'static [Route]) -> Self {
        let server = server(move |request| {
            let known = route(ACCOUNT, request);
            if known.0 == 404 { route(table, request) } else { known }
        })
        .await;
        let rig = Rig::new();
        let client = rig.client("acme/Mac Fleet", &server.uri());
        let forge = BuildkiteForge::connect(client, settings).await.unwrap();
        let while_connecting = requests(&server).await.len();
        Self {
            rig,
            server,
            forge,
            while_connecting,
        }
    }

    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await.split_off(self.while_connecting)
    }
}

/// Process 300 of `mac-1`, where 200 runs too.
fn settings(labels: &[&str]) -> BuildkiteSettings {
    BuildkiteSettings {
        account: AccountName::new("ci").unwrap(),
        labels: owned(labels),
        serves_sizes: false,
        engine: EngineProcess {
            host: "mac-1".to_owned(),
            pid: 300,
            is_running: |pid| pid == 200,
        },
    }
}
