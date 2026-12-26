//! The requests kinhin sends to GitLab. Ported from `GitLabClient.swift`.

mod jobs;
mod repositories;
mod runners;

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use kinhin_domain::{ForgeId, ForgeRateLimit};
use percent_encoding::utf8_percent_encode;
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;

pub(super) use jobs::Status;

use super::GitLabCredentials;
use super::models::{Group, Project, Runner, Scope, TokenInfo, Version};
use crate::cache::SharedList;
use crate::http::encoding::QUERY_VALUE;
use crate::http::{Answer, Call, MAX_RESPONSE_BYTES, Services, Style, Transport};
use crate::json::decode;
use crate::{Error, ForgeHttp};

const FORGE: ForgeId = ForgeId::GitLab;
/// How many entries a page is asked for: the most there are.
const PAGE_SIZE: usize = 100;
/// The most pages of a list.
const MAX_PAGES: usize = 50;
/// How long the runner list is good. Every instance watches it, each second.
const RUNNERS_TTL: Duration = Duration::from_secs(3);
/// How long the list of a group's projects is good.
const PROJECTS_TTL: Duration = Duration::from_mins(5);
/// The first release that can create runners.
const OLDEST_RELEASE: u32 = 16;
/// The first release that always knows the state `canceling`. A server refuses to list jobs in a state it does not know.
const CANCELING_RELEASE: u32 = 17;
/// What a token must be allowed to do, unless it may do everything (`api`).
const NEEDED_SCOPES: [&str; 3] = ["create_runner", "manage_runner", "read_api"];

/// A client for one account on GitLab.
pub struct GitLabClient {
    credentials: GitLabCredentials,
    transport: Transport,
    runners: SharedList<Runner>,
    projects: SharedList<Project>,
    /// Whether the server said that it is [`CANCELING_RELEASE`] or newer.
    has_canceling: AtomicBool,
}

impl GitLabClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: GitLabCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(style) = Style::gitlab(token) else {
            return Err(Error::Unauthorized { forge: FORGE });
        };
        Ok(Self {
            credentials,
            transport: Transport::new(http, style),
            runners: SharedList::new(RUNNERS_TTL),
            projects: SharedList::new(PROJECTS_TTL),
            has_canceling: AtomicBool::new(false),
        })
    }

    pub(super) const fn credentials(&self) -> &GitLabCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    pub(super) fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.transport.rate_limit()
    }

    /// Whether the scope is a project or, failing that, a group. It also shows whether the token is good at all.
    pub(super) async fn resolve_scope(&self) -> Result<Scope, Error> {
        let scope = &self.credentials.unified.scope;
        let path = encoded(scope);
        match self.get("project", &format!("/projects/{path}")).await {
            Ok(project) => return Ok(Scope::Project(project)),
            Err(Error::NotFound { .. }) => {}
            Err(error) => return Err(error),
        }
        match self.get::<Group>("group", &format!("/groups/{path}")).await {
            Ok(group) => Ok(Scope::Group(group.id)),
            Err(Error::NotFound { forge, .. }) => Err(Error::NotFound {
                forge,
                what: format!("project or group '{scope}'"),
            }),
            Err(error) => Err(error),
        }
    }

    /// Refuses a server that cannot create runners and a token that lacks a scope. A server that does not say either is
    /// taken as good: creating a runner shows it then.
    pub(super) async fn check(&self) -> Result<(), Error> {
        match self.get::<Version>("version", "/version").await {
            Ok(Version { version }) => {
                let major = version.split(|c: char| !c.is_ascii_digit()).next();
                let major = major.and_then(|major| major.parse::<u32>().ok());
                if major.is_some_and(|major| major < OLDEST_RELEASE) {
                    return Err(Error::UnsupportedGitLab(version));
                }
                let has_canceling = major.is_some_and(|major| major >= CANCELING_RELEASE);
                self.has_canceling.store(has_canceling, Ordering::Relaxed);
            }
            Err(error) => self.note(&format!("could not read the server version: {error}")),
        }
        match self
            .get::<TokenInfo>("token info", "/personal_access_tokens/self")
            .await
        {
            Ok(TokenInfo { scopes }) => {
                let has = |scope: &str| scopes.iter().any(|granted| granted == scope);
                let missing: Vec<_> = NEEDED_SCOPES.into_iter().filter(|scope| !has(scope)).collect();
                if !has("api") && !missing.is_empty() {
                    return Err(Error::InsufficientGitLabScopes(missing));
                }
            }
            Err(error) => self.note(&format!("could not read the scopes of the token: {error}")),
        }
        Ok(())
    }

    /// Logs a failure that has a fallback.
    fn note(&self, text: &str) {
        self.services().log.debug(FORGE.as_str(), text);
    }

    /// All pages of a list. `path` has a query.
    async fn paged<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<Vec<T>, Error> {
        let mut found = Vec::new();
        let mut page = 1;
        for _ in 0..MAX_PAGES {
            let path = format!("{path}&per_page={PAGE_SIZE}&page={page}");
            let answer = self.send(Call::new(Method::GET, self.url(&path), MAX_RESPONSE_BYTES));
            let Answer { headers, body, .. } = answer.await?;
            let batch: Vec<T> = decode(FORGE, what, &body)?;
            // Only a page further on is followed, so whatever a server says, the reading ends.
            let next = headers.get("x-next-page").and_then(|next| page_number(next.as_bytes()));
            let next = next.filter(|next| *next > page && !batch.is_empty());
            found.extend(batch);
            let Some(next) = next else { break };
            page = next;
        }
        Ok(found)
    }

    /// Reads the JSON at `path`. `what` names it in an error.
    async fn get<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<T, Error> {
        let answer = self.send(Call::new(Method::GET, self.url(path), MAX_RESPONSE_BYTES));
        decode(FORGE, what, &answer.await?.body)
    }

    async fn send(&self, call: Call) -> Result<Answer, Error> {
        self.transport.call(call).await
    }

    /// `path` with its query, both encoded.
    fn url(&self, path: &str) -> Url {
        let mut url = self.credentials.api.clone();
        let (path, query) = path
            .split_once('?')
            .map_or((path, None), |(path, query)| (path, Some(query)));
        url.set_path(&format!("{}{path}", url.path()));
        url.set_query(query);
        url
    }
}

/// `grp/sub/proj` as `grp%2Fsub%2Fproj`, the one part of a path that GitLab takes for a project or a file.
fn encoded(text: &str) -> String {
    utf8_percent_encode(text, QUERY_VALUE).to_string()
}

/// The page a header names: one to six digits and nothing else.
fn page_number(header: &[u8]) -> Option<u32> {
    let text = std::str::from_utf8(header).ok()?;
    let is_number = (1..=6).contains(&text.len()) && text.bytes().all(|byte| byte.is_ascii_digit());
    text.parse().ok().filter(|_| is_number)
}

#[cfg(test)]
mod tests {
    use super::*;

    // GitLabClientTests, HostileForgeTests: the page numbers
    #[test]
    fn a_page_is_a_plain_number() {
        for (header, page) in [
            ("2", Some(2)),
            ("999999", Some(999_999)),
            ("", None),
            ("1000000", None),
            ("+2", None),
            ("2&x=1", None),
            ("é", None),
        ] {
            assert_eq!(page_number(header.as_bytes()), page, "{header:?}");
        }
        assert_eq!(page_number(&[0xff]), None);
    }
}
