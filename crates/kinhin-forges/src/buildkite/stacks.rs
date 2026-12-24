//! What reserves a job for one agent and gives it a token for that job alone. Ported from `BuildkiteStacksClient.swift`.
//!
//! It is part of the API for agents, <https://buildkite.com/docs/apis/agent-api/stacks>, and uses the token of the
//! cluster, which never leaves this machine.

use std::collections::BTreeMap;

use kinhin_domain::{ForgeId, Secret};
use percent_encoding::utf8_percent_encode;
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};

use crate::http::encoding::QUERY_VALUE;
use crate::http::{Call, MAX_RESPONSE_BYTES, Services, Style, Transport};
use crate::json::decode;
use crate::{Error, ForgeHttp};

const FORGE: ForgeId = ForgeId::Buildkite;

pub(super) struct StacksClient {
    transport: Transport,
    api: Url,
}

/// A job that waits, and that no stack holds.
#[derive(Deserialize)]
pub(super) struct ScheduledJob {
    pub(super) id: String,
    pub(super) priority: Option<i64>,
    pub(super) agent_query_rules: Option<Vec<String>>,
}

#[derive(Deserialize)]
struct ScheduledJobs {
    jobs: Vec<ScheduledJob>,
    page_info: Option<PageInfo>,
    cluster_queue: Option<ClusterQueue>,
}

#[derive(Deserialize)]
struct PageInfo {
    has_next_page: bool,
    end_cursor: Option<String>,
}

#[derive(Deserialize)]
struct ClusterQueue {
    dispatch_paused: Option<bool>,
}

#[derive(Serialize)]
struct NewStack<'a> {
    key: &'a str,
    metadata: BTreeMap<&'a str, &'a str>,
    queue_key: &'a str,
    r#type: &'a str,
}

/// The jobs a request is about, and for how long.
#[derive(Default, Serialize)]
struct Jobs<'a> {
    job_uuids: &'a [&'a str],
    #[serde(skip_serializing_if = "Option::is_none")]
    reservation_expiry_seconds: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    token_lifetime_seconds: Option<u64>,
}

#[derive(Deserialize)]
struct Reserved {
    reserved: Vec<String>,
}

#[derive(Deserialize)]
struct Issued {
    job_acquisition_tokens: Vec<JobToken>,
}

#[derive(Deserialize)]
struct JobToken {
    job_uuid: String,
    job_acquisition_token: String,
}

#[derive(Deserialize)]
struct States {
    states: BTreeMap<String, String>,
}

impl StacksClient {
    /// The most pages of jobs that are looked through.
    const PAGES: std::ops::Range<u32> = 0..10;

    /// A client with the `token` of a cluster.
    pub(super) fn new(http: ForgeHttp, token: &Secret<String>, api: Url) -> Result<Self, Error> {
        let style = Style::buildkite_agents(token).ok_or(Error::Unauthorized { forge: FORGE })?;
        let transport = Transport::new(http, style);
        Ok(Self { transport, api })
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    /// Makes the stack `key` for `queue`. It does not matter if there is one.
    pub(super) async fn register(&self, key: &str, queue: &str) -> Result<(), Error> {
        let stack = NewStack {
            key,
            metadata: BTreeMap::new(),
            queue_key: queue,
            r#type: "custom",
        };
        self.send(Method::POST, "register", &stack).await.map(drop)
    }

    /// The jobs that wait in `queue`: none while it is paused.
    pub(super) async fn scheduled_jobs(&self, key: &str, queue: &str) -> Result<Vec<ScheduledJob>, Error> {
        let mut url = self.url(&format!("{key}/scheduled-jobs"));
        let query = format!("queue_key={}&limit=100", utf8_percent_encode(queue, QUERY_VALUE));
        url.set_query(Some(&query));
        let mut found = Vec::new();
        for _ in Self::PAGES {
            let body = self
                .transport
                .send(Method::GET, url.clone(), MAX_RESPONSE_BYTES)
                .await?;
            let page: ScheduledJobs = decode(FORGE, "scheduled jobs", &body)?;
            if page.cluster_queue.and_then(|queue| queue.dispatch_paused) == Some(true) {
                return Ok(Vec::new());
            }
            found.extend(page.jobs);
            let info = page.page_info.filter(|info| info.has_next_page);
            let Some(cursor) = info.and_then(|info| info.end_cursor) else {
                break;
            };
            let cursor = utf8_percent_encode(&cursor, QUERY_VALUE);
            url.set_query(Some(&format!("{query}&after={cursor}")));
        }
        Ok(found)
    }

    /// Holds the job `id` for this stack for `seconds`. `false` when somebody else has it.
    pub(super) async fn reserve(&self, key: &str, id: &str, seconds: u64) -> Result<bool, Error> {
        let jobs = Jobs {
            job_uuids: &[id],
            reservation_expiry_seconds: Some(seconds),
            ..Jobs::default()
        };
        let path = format!("{key}/scheduled-jobs/batch-reserve");
        let Reserved { reserved } = self.ask(Method::PUT, "reservation", &path, &jobs).await?;
        Ok(reserved.iter().any(|reserved| reserved == id))
    }

    /// A token that registers one agent, which can take nothing but the job `id`. `None` when Buildkite gives none.
    pub(super) async fn job_token(&self, key: &str, id: &str, seconds: u64) -> Result<Option<Secret<String>>, Error> {
        let jobs = Jobs {
            job_uuids: &[id],
            token_lifetime_seconds: Some(seconds),
            ..Jobs::default()
        };
        let path = format!("{key}/job-acquisition-tokens");
        let issued: Issued = self.ask(Method::POST, "job acquisition token", &path, &jobs).await?;
        let mut tokens = issued.job_acquisition_tokens.into_iter();
        let token = tokens.find(|token| token.job_uuid == id && !token.job_acquisition_token.is_empty());
        Ok(token.map(|token| {
            let token = token.job_acquisition_token;
            self.services().redactor.register_registration_secret(&token);
            Secret::new(token)
        }))
    }

    /// The state of each job of `ids`, at most 1000.
    pub(super) async fn job_states(&self, key: &str, ids: &[&str]) -> Result<BTreeMap<String, String>, Error> {
        let jobs = Jobs {
            job_uuids: ids,
            ..Jobs::default()
        };
        let path = format!("{key}/jobs/get-states");
        let States { states } = self.ask(Method::POST, "job states", &path, &jobs).await?;
        Ok(states)
    }

    async fn ask<T: DeserializeOwned>(
        &self,
        method: Method,
        what: &'static str,
        path: &str,
        jobs: &Jobs<'_>,
    ) -> Result<T, Error> {
        decode(FORGE, what, &self.send(method, path, jobs).await?)
    }

    async fn send(&self, method: Method, path: &str, body: &(impl Serialize + Sync)) -> Result<Vec<u8>, Error> {
        // Structs of texts and numbers can always be written.
        let json = serde_json::to_string(body).unwrap_or_default();
        let call = Call::new(method, self.url(path), MAX_RESPONSE_BYTES).with_json(json);
        Ok(self.transport.call(call).await?.body)
    }

    /// `path` has the key of a stack, which has nothing to encode, and fixed words.
    fn url(&self, path: &str) -> Url {
        let mut url = self.api.clone();
        url.set_path(&format!("/v3/stacks/{path}"));
        url
    }
}
