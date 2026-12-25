//! The requests kinhin sends to Azure DevOps. Ported from `AzureDevOpsClient.swift`.

use std::time::Duration;

use kinhin_domain::{ForgeId, counted};
use percent_encoding::utf8_percent_encode;
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;
use serde_json::Value;

use super::AzureDevOpsCredentials;
use super::demands::is_same;
use super::models::{Agent, Build, BuildPlace, Disabled, JobRequest, List, Pool, Timeline, readable};
use crate::cache::SharedList;
use crate::http::encoding::{QUERY_VALUE, identifier};
use crate::http::{Call, MAX_RESPONSE_BYTES, Services, Style, Transport};
use crate::json::decode;
use crate::{Error, ForgeHttp, RepoRef};

const FORGE: ForgeId = ForgeId::AzureDevOps;
/// The version that both Azure DevOps Services and Azure DevOps Server 2022 have. Every request has to name one.
const API_VERSION: &str = "7.0";
/// How long the agents and the jobs are good. Every instance watches the agents, each second, and one read of the jobs
/// shows what waits and what runs.
const TTL: Duration = Duration::from_secs(3);
const POOLS: &str = "/_apis/distributedtask/pools";
/// Leaves out the pools whose agents the token may not add or remove.
const MANAGEABLE: &str = "actionFilter=manage&";

/// A client for one account on Azure DevOps.
pub struct AzureDevOpsClient {
    credentials: AzureDevOpsCredentials,
    transport: Transport,
    agents: SharedList<Agent>,
    requests: SharedList<JobRequest>,
}

impl AzureDevOpsClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: AzureDevOpsCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(style) = Style::azure_devops(token) else {
            return Err(Error::Unauthorized { forge: FORGE });
        };
        Ok(Self {
            credentials,
            transport: Transport::new(http, style),
            agents: SharedList::new(TTL),
            requests: SharedList::new(TTL),
        })
    }

    pub(super) const fn credentials(&self) -> &AzureDevOpsCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    /// The pool of the account. It fails for everything that would keep its agents from registering.
    pub(super) async fn resolve_pool(&self) -> Result<Pool, Error> {
        let name = self.credentials.pool();
        let query = format!("poolName={}&", utf8_percent_encode(name, QUERY_VALUE));
        let managed = self.pools(&format!("{query}{MANAGEABLE}")).await?;
        if let Some(pool) = managed.into_iter().find(|pool| is_same(&pool.name, name)) {
            return Ok(pool);
        }
        let visible = self.pools(&query).await?;
        Err(if visible.iter().any(|pool| is_same(&pool.name, name)) {
            Error::UnmanageableAzurePool(name.to_owned())
        } else {
            Error::UnknownAzurePool(name.to_owned())
        })
    }

    /// The pools that the token can manage, by name, for the user to pick from.
    ///
    /// # Errors
    /// [`Error`] when Azure DevOps does not list them.
    pub async fn list_scopes(&self) -> Result<Vec<RepoRef>, Error> {
        let pools = self.pools(MANAGEABLE).await?.into_iter();
        let mut found: Vec<_> = pools
            .map(|pool| RepoRef {
                full_name: pool.name,
                is_private: false,
                has_actions_enabled: None,
            })
            .collect();
        RepoRef::sort(&mut found);
        Ok(found)
    }

    async fn pools(&self, query: &str) -> Result<Vec<Pool>, Error> {
        self.list("agent pools", POOLS, query).await
    }

    /// The agents of the pool with their job, at most three seconds old.
    pub(super) async fn agents(&self, pool: i64) -> Result<Vec<Agent>, Error> {
        let clock = &*self.services().clock;
        self.agents.get(clock, self.fresh_agents(pool)).await
    }

    /// The same as they are now.
    pub(super) async fn fresh_agents(&self, pool: i64) -> Result<Vec<Agent>, Error> {
        let query = "includeAssignedRequest=true&includeLastCompletedRequest=true&";
        self.list("agents", &format!("{POOLS}/{pool}/agents"), query).await
    }

    /// Has the next [`agents`](Self::agents) ask Azure DevOps.
    pub(super) fn forget_agents(&self) {
        self.agents.invalidate();
    }

    /// The agents with what they say they can do, which is a larger answer.
    pub(super) async fn capable_agents(&self, pool: i64) -> Result<Vec<Agent>, Error> {
        let path = format!("{POOLS}/{pool}/agents");
        self.list("agents", &path, "includeCapabilities=true&").await
    }

    /// Deletes the record of an agent. One that is gone already is as good as deleted.
    pub(super) async fn delete_agent(&self, pool: &Pool, id: i64) -> Result<(), Error> {
        let url = self.url(&agent_path(pool, id), "");
        match self.transport.send(Method::DELETE, url, MAX_RESPONSE_BYTES).await {
            Err(Error::NotFound { .. }) => {
                let text = format!("agent {id} is already gone from pool {}", pool.name);
                self.services().log.info(FORGE.as_str(), &text);
                Ok(())
            }
            deleted => deleted.map(drop),
        }
    }

    /// Has Azure give the agent no further job. The one it has goes on.
    pub(super) async fn disable_agent(&self, pool: &Pool, id: i64) -> Result<(), Error> {
        // A struct of plain values can always be written.
        let json = serde_json::to_string(&Disabled { enabled: false, id }).unwrap_or_default();
        let url = self.url(&agent_path(pool, id), "");
        let call = Call::new(Method::PATCH, url, MAX_RESPONSE_BYTES).with_json(json);
        let disabled = self.transport.call(call).await;
        self.forget_agents();
        disabled.map(drop)
    }

    /// The jobs of the pool that are not over, at most three seconds old.
    pub(super) async fn requests(&self, pool: i64) -> Result<Vec<JobRequest>, Error> {
        let clock = &*self.services().clock;
        let path = format!("{POOLS}/{pool}/jobrequests");
        let fetch = self.list("job requests", &path, "completedRequestCount=0&");
        let requests = self.requests.get(clock, fetch).await?.into_iter();
        Ok(requests.filter(|request| !request.is_finished()).collect())
    }

    /// The same with the newest `finished` ones that are over. Those that cannot be read are left out.
    pub(super) async fn recent_requests(&self, pool: i64, finished: usize) -> Result<Vec<JobRequest>, Error> {
        let path = format!("{POOLS}/{pool}/jobrequests");
        let list: List<Value> = self
            .get(
                "recent job requests",
                &path,
                &format!("completedRequestCount={finished}&"),
            )
            .await?;
        let (requests, skipped) = readable(list);
        if skipped > 0 {
            let requests = counted(skipped, "job request", "job requests");
            let text = format!("skipped {requests} kinhin could not read");
            self.services().log.warn(FORGE.as_str(), &text);
        }
        Ok(requests)
    }

    /// The jobs of a build and what is shown above them, which is left out when Azure DevOps does not say it.
    pub(super) async fn build(&self, place: &BuildPlace<'_>) -> Result<(Timeline, Build), Error> {
        let path = build_path(place)?;
        let timeline = self.get("build timeline", &format!("{path}/timeline"), "").await?;
        Ok((timeline, self.get("build", &path, "").await.unwrap_or_default()))
    }

    /// The log `log` of a build, which is that of a job or of a task.
    pub(super) async fn build_log(&self, place: &BuildPlace<'_>, log: i64) -> Result<String, Error> {
        let url = self.url(&format!("{}/logs/{log}", build_path(place)?), "");
        let call = Call::new(Method::GET, url, MAX_RESPONSE_BYTES).accepting("text/plain");
        let answer = self.transport.call(call).await?;
        Ok(String::from_utf8_lossy(&answer.body).into_owned())
    }

    async fn list<T: DeserializeOwned>(&self, what: &'static str, path: &str, query: &str) -> Result<Vec<T>, Error> {
        let List { value } = self.get(what, path, query).await?;
        Ok(value)
    }

    /// Reads the JSON at `path`. `what` names it in an error.
    async fn get<T: DeserializeOwned>(&self, what: &'static str, path: &str, query: &str) -> Result<T, Error> {
        let body = self
            .transport
            .send(Method::GET, self.url(path, query), MAX_RESPONSE_BYTES);
        decode(FORGE, what, &body.await?)
    }

    /// `path` is encoded, and so is `query`, which is empty or ends with `&`.
    fn url(&self, path: &str, query: &str) -> Url {
        let mut url = self.credentials.base.clone();
        let base = url.path().trim_end_matches('/').to_owned();
        url.set_path(&(base + path));
        url.set_query(Some(&format!("{query}api-version={API_VERSION}")));
        url
    }
}

fn agent_path(pool: &Pool, id: i64) -> String {
    format!("{POOLS}/{}/agents/{id}", pool.id)
}

/// The project is from an answer, so it is looked at before the token is sent there.
fn build_path(BuildPlace { project, build }: &BuildPlace<'_>) -> Result<String, Error> {
    let project = identifier(FORGE, project, "the project id is not a plain identifier")?;
    Ok(format!("/{project}/_apis/build/builds/{build}"))
}
