//! The requests kinhin sends to Buildkite. Ported from `BuildkiteClient.swift`.
//!
//! The API is for a whole organization. Only its answers say what belongs to the cluster.

use std::time::Duration;

use kinhin_domain::{ForgeId, RedactedText, Secret};
use percent_encoding::utf8_percent_encode;
use reqwest::header::LINK;
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;

use super::BuildkiteCredentials;
use super::models::{
    Agent, AgentToken, Build, Cluster, CreatedAgentToken, JobLog, NewAgentToken, Organization, Queue, TokenInfo,
};
use crate::cache::SharedList;
use crate::http::encoding::QUERY_VALUE;
use crate::http::{Answer, Call, MAX_RESPONSE_BYTES, Services, Style, Transport, pagination};
use crate::json::decode;
use crate::{Error, ForgeHttp, RepoRef};

const FORGE: ForgeId = ForgeId::Buildkite;
/// How long the agents and the builds are good. Every instance watches the agents, each second, and one read of the
/// builds shows what waits, what runs and the live view.
const TTL: Duration = Duration::from_secs(3);
/// What a token must be allowed to do.
const NEEDED_SCOPES: [&str; 5] = [
    "read_agents",
    "write_agents",
    "read_builds",
    "read_clusters",
    "write_clusters",
];

/// A client for one account on Buildkite.
pub struct BuildkiteClient {
    credentials: BuildkiteCredentials,
    transport: Transport,
    agents: SharedList<Agent>,
    builds: SharedList<Build>,
}

impl BuildkiteClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: BuildkiteCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(style) = Style::buildkite(token) else {
            return Err(Error::Unauthorized { forge: FORGE });
        };
        Ok(Self {
            credentials,
            transport: Transport::new(http, style),
            agents: SharedList::new(TTL),
            builds: SharedList::new(TTL),
        })
    }

    pub(super) const fn credentials(&self) -> &BuildkiteCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    /// Refuses a token that lacks a scope.
    pub(super) async fn check_scopes(&self) -> Result<(), Error> {
        let TokenInfo { scopes } = self.get("access token", "/v2/access-token").await?;
        let is_missing = |scope: &&str| !scopes.iter().any(|granted| granted == scope);
        let missing: Vec<_> = NEEDED_SCOPES.into_iter().filter(is_missing).collect();
        if missing.is_empty() {
            Ok(())
        } else {
            Err(Error::InsufficientBuildkiteScopes(missing))
        }
    }

    /// The cluster with the id the scope names or, failing that, with its name in whatever case.
    pub(super) async fn resolve_cluster(&self) -> Result<Cluster, Error> {
        let (organization, wanted) = self.credentials.parts()?;
        let mut clusters = self.clusters(organization).await?;
        let found = clusters.iter().position(|cluster| cluster.id == wanted).or_else(|| {
            let name = wanted.to_lowercase();
            clusters.iter().position(|cluster| cluster.name.to_lowercase() == name)
        });
        let Some(cluster) = found.map(|index| clusters.swap_remove(index)) else {
            return Err(Error::UnknownBuildkiteCluster {
                organization: organization.to_owned(),
                cluster: wanted.to_owned(),
            });
        };
        identifier(&cluster.id, "the cluster id is not a plain identifier")?;
        Ok(cluster)
    }

    async fn clusters(&self, organization: &str) -> Result<Vec<Cluster>, Error> {
        let path = format!("/v2/organizations/{}/clusters", encoded(organization)?);
        self.paged("clusters", &path, "").await
    }

    /// Every cluster the token can see, as `org-slug/cluster`, for the user to pick from.
    ///
    /// # Errors
    /// [`Error`] when Buildkite does not list them.
    pub async fn list_scopes(&self) -> Result<Vec<RepoRef>, Error> {
        let organizations: Vec<Organization> = self.paged("organizations", "/v2/organizations", "").await?;
        let mut found = Vec::new();
        for Organization { slug } in organizations {
            let clusters = self.clusters(&slug).await?.into_iter();
            found.extend(clusters.map(|cluster| RepoRef {
                full_name: format!("{slug}/{}", cluster.name),
                is_private: false,
                has_actions_enabled: None,
            }));
        }
        RepoRef::sort(&mut found);
        Ok(found)
    }

    pub(super) async fn queues(&self, cluster: &Cluster) -> Result<Vec<Queue>, Error> {
        let path = format!("{}/queues", self.cluster_path(cluster));
        self.paged("queues", &path, "").await
    }

    /// The tokens that agents of `cluster` register with, without their values.
    pub(super) async fn agent_tokens(&self, cluster: &Cluster) -> Result<Vec<AgentToken>, Error> {
        let path = format!("{}/tokens", self.cluster_path(cluster));
        self.paged("agent tokens", &path, "").await
    }

    /// Makes a token that agents of `cluster` register with. Buildkite never shows it again.
    pub(super) async fn create_agent_token(
        &self,
        cluster: &Cluster,
        description: &str,
    ) -> Result<Secret<String>, Error> {
        let url = self.url(&format!("{}/tokens", self.cluster_path(cluster)));
        // A struct of texts can always be written.
        let json = serde_json::to_string(&NewAgentToken { description }).unwrap_or_default();
        let call = Call::new(Method::POST, url, MAX_RESPONSE_BYTES).with_json(json);
        let created: CreatedAgentToken = decode(FORGE, "agent token", &self.transport.call(call).await?.body)?;
        let Some(token) = created.token.filter(|token| !token.is_empty()) else {
            let what = "agent token: the response carried no token value";
            return Err(Error::UnusableAnswer { forge: FORGE, what });
        };
        self.services().redactor.register_registration_secret(&token);
        Ok(Secret::new(token))
    }

    pub(super) async fn delete_agent_token(&self, cluster: &Cluster, token: &AgentToken) -> Result<(), Error> {
        let id = identifier(&token.id, "the agent token id is not a plain identifier")?;
        let url = self.url(&format!("{}/tokens/{id}", self.cluster_path(cluster)));
        let deleted = self.transport.send(Method::DELETE, url, MAX_RESPONSE_BYTES).await;
        deleted.map(drop)
    }

    /// The agents of the organization that are connected, at most three seconds old.
    pub(super) async fn agents(&self) -> Result<Vec<Agent>, Error> {
        let path = format!("{}/agents", self.organization_path());
        let clock = &*self.services().clock;
        self.agents.get(clock, self.paged("agents", &path, "")).await
    }

    /// Has the next [`agents`](Self::agents) ask Buildkite.
    pub(super) fn forget_agents(&self) {
        self.agents.invalidate();
    }

    /// Stops an agent and whatever it runs. One that is not connected any more is as good as stopped.
    pub(super) async fn stop_agent(&self, id: &str) -> Result<(), Error> {
        let id = identifier(id, "the agent id is not a plain identifier")?;
        let url = self.url(&format!("{}/agents/{id}/stop", self.organization_path()));
        let call = Call::new(Method::PUT, url, MAX_RESPONSE_BYTES).with_json(r#"{"force":true}"#.to_owned());
        let stopped = self.transport.call(call).await;
        self.forget_agents();
        match stopped {
            Ok(_) => Ok(()),
            Err(Error::Http { status: 400, .. }) => {
                let text = format!("agent {id} is not connected; nothing to stop");
                self.services().log.info(FORGE.as_str(), &text);
                Ok(())
            }
            Err(error) => Err(error),
        }
    }

    /// The builds of the organization that are not over, with their jobs, at most three seconds old.
    pub(super) async fn builds(&self) -> Result<Vec<Build>, Error> {
        let path = format!("{}/builds", self.organization_path());
        let states = "state%5B%5D=scheduled&state%5B%5D=running&state%5B%5D=failing&";
        let clock = &*self.services().clock;
        self.builds.get(clock, self.paged("builds", &path, states)).await
    }

    pub(super) async fn build(&self, pipeline: &str, number: u64) -> Result<Build, Error> {
        self.get("build", &self.build_path(pipeline, number)?).await
    }

    /// The log of a job so far. The token needs `read_build_logs` for it.
    pub(super) async fn job_log(&self, pipeline: &str, build: u64, job: &str) -> Result<String, Error> {
        let path = format!("{}/jobs/{}/log", self.build_path(pipeline, build)?, encoded(job)?);
        let JobLog { content } = self.get("job log", &path).await?;
        Ok(content.unwrap_or_default())
    }

    fn organization_path(&self) -> String {
        // It has nothing but letters, digits and `-`, so it is one part of a path.
        let organization = utf8_percent_encode(self.credentials.organization(), QUERY_VALUE);
        format!("/v2/organizations/{organization}")
    }

    /// `cluster` is from [`resolve_cluster`](Self::resolve_cluster), which has looked at its id.
    fn cluster_path(&self, cluster: &Cluster) -> String {
        format!("{}/clusters/{}", self.organization_path(), cluster.id)
    }

    fn build_path(&self, pipeline: &str, number: u64) -> Result<String, Error> {
        let organization = self.organization_path();
        Ok(format!(
            "{organization}/pipelines/{}/builds/{number}",
            encoded(pipeline)?
        ))
    }

    /// All pages of the list at `path`. `query` is empty or ends with `&`.
    async fn paged<T: DeserializeOwned>(&self, what: &'static str, path: &str, query: &str) -> Result<Vec<T>, Error> {
        let mut url = self.url(path);
        url.set_query(Some(&format!("{query}per_page=100")));
        let mut found = Vec::new();
        for _ in pagination::PAGES {
            let call = Call::new(Method::GET, url, MAX_RESPONSE_BYTES);
            let Answer { headers, body, .. } = self.transport.call(call).await?;
            let batch: Vec<T> = decode(FORGE, what, &body)?;
            let link = headers.get(LINK).and_then(|link| link.to_str().ok());
            let next = link.and_then(next_page).filter(|_| !batch.is_empty());
            found.extend(batch);
            let Some(next) = next else { break };
            url = self.trusted(next)?;
        }
        Ok(found)
    }

    /// The address of the next page. The token goes there, so it has to be on the server of the first one.
    fn trusted(&self, link: &str) -> Result<Url, Error> {
        let is_api = |url: &Url| {
            url.origin() == self.credentials.api.origin() && url.username().is_empty() && url.password().is_none()
        };
        Url::parse(link).ok().filter(is_api).ok_or_else(|| {
            let link = RedactedText::new(link, &*self.services().redactor);
            Error::UntrustedBuildkiteLink(link)
        })
    }

    /// Reads the JSON at `path`. `what` names it in an error.
    async fn get<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<T, Error> {
        let body = self.transport.send(Method::GET, self.url(path), MAX_RESPONSE_BYTES);
        decode(FORGE, what, &body.await?)
    }

    /// `path` is encoded.
    fn url(&self, path: &str) -> Url {
        let mut url = self.credentials.api.clone();
        url.set_path(path);
        url
    }
}

/// `name` as one part of a path. An address drops the parts `.` and `..`, however they are written.
fn encoded(name: &str) -> Result<String, Error> {
    if matches!(name, "" | "." | "..") {
        let what = "a name in the answer is not usable in an address";
        return Err(Error::UnusableAnswer { forge: FORGE, what });
    }
    Ok(utf8_percent_encode(name, QUERY_VALUE).to_string())
}

/// `id`, which has letters, digits, `-` and `_`. `what` says what is wrong otherwise.
fn identifier<'a>(id: &'a str, what: &'static str) -> Result<&'a str, Error> {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'_');
    if id.is_empty() || !id.bytes().all(is_plain) {
        return Err(Error::UnusableAnswer { forge: FORGE, what });
    }
    Ok(id)
}

/// The target of the `rel="next"` entry of a `Link` header (RFC 8288).
fn next_page(link: &str) -> Option<&str> {
    link.split(',').find_map(|entry| {
        let (target, parameters) = entry.split_once(';')?;
        let target = target.trim().strip_prefix('<')?.strip_suffix('>')?;
        parameters
            .split(';')
            .any(|part| part.replace(' ', "") == r#"rel="next""#)
            .then_some(target)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteClientTests.testNextPageParsing
    #[test]
    fn the_next_page_is_the_link_that_says_so() {
        for (link, target) in [
            (
                r#"<https://a/x?page=3>; rel="next", <https://a/b>; rel="last""#,
                Some("https://a/x?page=3"),
            ),
            (
                r#"<https://a/1>; rel="prev", <https://a/3>; rel = "next""#,
                Some("https://a/3"),
            ),
            (r#"<https://a/b?page=1>; rel="prev""#, None),
            (r#"https://a/b; rel="next""#, None),
            (r#"<https://a/b; rel="next""#, None),
            ("", None),
        ] {
            assert_eq!(next_page(link), target, "{link}");
        }
    }

    // ForgePathIDTests, and BuildkiteClient.url
    #[test]
    fn what_an_answer_names_cannot_lead_elsewhere() {
        assert_eq!(encoded("a b/../c?#%").unwrap(), "a%20b%2F..%2Fc%3F%23%25");
        for bad in ["", ".", ".."] {
            assert!(encoded(bad).is_err(), "{bad}");
        }
        assert_eq!(identifier("0190-a_B", "").unwrap(), "0190-a_B");
        for bad in ["", "a/b", "..", "a%2fb", "é"] {
            assert!(identifier(bad, "").is_err(), "{bad}");
        }
    }
}
