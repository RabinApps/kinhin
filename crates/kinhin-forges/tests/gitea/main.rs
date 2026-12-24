//! Gitea and Forgejo against scripted servers: the paths, queries, headers and pages of every request, and what comes of
//! every answer. `live.rs` runs against a real server when asked to.
#![cfg(test)]

mod busy;
mod client;
mod forge;
mod history;
mod live;
mod outcomes;
mod raw;
mod repositories;
#[path = "../support/mod.rs"]
mod support;
mod transport;

use kinhin_domain::{AccountName, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaForge, GiteaServer, GiteaSettings};
use wiremock::MockServer;

use support::{Rig, Route, assert_masked, owned, requests, route, routes, server};

const TOKEN: &str = "gta_0123456789abcdef0123456789abcdef";
const TOKEN_PATH: &str = "GET /api/v1/repos/acme/web/actions/runners/registration-token";
const VERSION_PATH: &str = "GET /api/v1/version";

impl Rig {
    fn credentials(&self, server: GiteaServer, scope: &str, instance: &str) -> GiteaCredentials {
        let token = Secret::new(TOKEN.to_owned());
        GiteaCredentials::new(server, token, scope, instance, false, &*self.services.redactor).unwrap()
    }

    /// A client of `acme/web` on a Gitea at `instance`.
    fn client(&self, instance: &str) -> GiteaClient {
        self.client_with(self.credentials(GiteaServer::Gitea, "acme/web", instance))
    }

    fn client_with(&self, credentials: GiteaCredentials) -> GiteaClient {
        GiteaClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials).unwrap()
    }
}

/// `GET /api/v1/repos/acme/web/actions<rest>`
fn actions(rest: &str) -> String {
    format!("GET /api/v1/repos/acme/web/actions{rest}")
}

/// A forge connected to a server, whose requests for that are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: GiteaForge,
    while_connecting: usize,
}

impl Connected {
    /// Connects to a server with the release `version` that answers everything else as `answer` says.
    async fn new(
        kind: GiteaServer,
        scope: &str,
        version: &'static str,
        answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static,
    ) -> Self {
        Self::with_floor(kind, scope, version, 0, answer).await
    }

    async fn with_floor(
        kind: GiteaServer,
        scope: &str,
        version: &'static str,
        demand_floor: usize,
        answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static,
    ) -> Self {
        let server = server(move |request| match request {
            VERSION_PATH => (200, format!(r#"{{"version":"{version}"}}"#)),
            _ if request.ends_with("/registration-token") => (200, r#"{"token":"registration"}"#.to_owned()),
            _ => answer(request),
        })
        .await;
        let rig = Rig::new();
        let client = rig.client_with(rig.credentials(kind, scope, &server.uri()));
        let forge = GiteaForge::connect(client, settings(demand_floor)).await.unwrap();
        let while_connecting = requests(&server).await.len();
        Self {
            rig,
            server,
            forge,
            while_connecting,
        }
    }

    /// The same for `acme/web` on Gitea 1.25, which answers from a table.
    async fn repository(table: &'static [Route]) -> Self {
        Self::new(GiteaServer::Gitea, "acme/web", "1.25.5", move |request| {
            route(table, request)
        })
        .await
    }

    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await.split_off(self.while_connecting)
    }
}

fn settings(demand_floor: usize) -> GiteaSettings {
    GiteaSettings {
        account: AccountName::new("work").unwrap(),
        labels: vec!["macos:host".to_owned()],
        pool_labels: vec!["linux".to_owned(), "macos:host".to_owned()],
        demand_floor,
    }
}
