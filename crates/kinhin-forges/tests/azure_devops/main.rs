//! Azure DevOps against scripted servers: the paths, queries, headers and bodies of every request, and what comes of every
//! answer. The answers have the shapes of Microsoft's reference of the REST API, version 7.0.
#![cfg(test)]

mod agents;
mod client;
mod connect;
mod history;
mod jobs;
mod outcomes;
mod pipeline;
mod single_job;
#[path = "../support/mod.rs"]
mod support;

use std::sync::{Arc, Mutex};

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::azure_devops::{
    AzureDevOpsClient, AzureDevOpsCredentials, AzureDevOpsForge, AzureDevOpsSettings, PoolAdvice,
};
use wiremock::MockServer;

use support::{Rig, Route, owned, requests, route, server};

const TOKEN: &str = "pat0123456789abcdef";
const POOLS: &str = "GET /acme/_apis/distributedtask/pools";
const AGENTS: &str = "GET /acme/_apis/distributedtask/pools/12/agents";
const REQUESTS: &str = "GET /acme/_apis/distributedtask/pools/12/jobrequests";
const NONE: &str = r#"{"count":0,"value":[]}"#;
const POOL: Route = (POOLS, 200, r#"{"count":1,"value":[{"id":12,"name":"Mac Fleet"}]}"#);

impl Rig {
    /// A client for the pool `scope` of the organization `acme` on a server at `address`.
    fn client(&self, scope: &str, address: &str) -> AzureDevOpsClient {
        let token = Secret::new(TOKEN.to_owned());
        let instance = format!("{address}/acme/");
        let credentials = AzureDevOpsCredentials::new(token, scope, &instance, false, &*self.services.redactor);
        AzureDevOpsClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials.unwrap()).unwrap()
    }
}

fn settings(labels: &[&str], advice: &Arc<PoolAdvice>) -> AzureDevOpsSettings {
    AzureDevOpsSettings {
        account: AccountName::new("ado").unwrap(),
        labels: owned(labels),
        advice: Arc::clone(advice),
    }
}

/// A forge for the pool `Mac Fleet`, whose requests to connect are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: AzureDevOpsForge,
    /// What comes before the answers that it was made with.
    now: Arc<Mutex<Vec<Route>>>,
    while_connecting: usize,
}

impl Connected {
    /// Its jobs have to demand `kinhin`. The server answers everything but the look at the pool from `table`.
    async fn new(table: &'static [Route]) -> Self {
        let now = Arc::<Mutex<Vec<Route>>>::default();
        let latest = Arc::clone(&now);
        let server = server(move |request| {
            let known = route(&latest.lock().unwrap(), request);
            let known = if known.0 == 404 { route(table, request) } else { known };
            if known.0 == 404 { route(&[POOL], request) } else { known }
        })
        .await;
        let rig = Rig::new();
        let client = rig.client("Mac Fleet", &server.uri());
        let forge = AzureDevOpsForge::connect(client, settings(&["kinhin"], &Arc::default())).await;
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

    /// The requests since it connected, without the version in their query.
    async fn requests(&self) -> Vec<String> {
        let asked = requests(&self.server).await.split_off(self.while_connecting);
        let bare = |request: &String| {
            let request = request.strip_suffix("api-version=7.0").unwrap();
            request.trim_end_matches(['?', '&']).to_owned()
        };
        asked.iter().map(bare).collect()
    }

    /// The same without those that only read.
    async fn changes(&self) -> Vec<String> {
        let mut asked = self.requests().await;
        asked.retain(|request| !request.starts_with("GET"));
        asked
    }
}
