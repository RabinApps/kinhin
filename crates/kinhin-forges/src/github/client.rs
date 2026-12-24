//! The requests kinhin sends to GitHub. Ported from `GitHubClient.swift`.

mod logs;
mod queue_actions;
mod repositories;
mod runs;

use std::time::Duration;

use kinhin_domain::{ForgeId, ForgeRateLimit, ForgeRunner, RegistrationToken};
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;

use super::GitHubCredentials;
use super::models::{PAGE_SIZE, Registration, Runner, RunnerPage};
use crate::cache::SharedList;
use crate::http::{MAX_RESPONSE_BYTES, Services, Style, Transport, pagination};
use crate::json::decode;
use crate::{Error, ForgeHttp};

pub(super) use queue_actions::QueueAction;

/// How long the runner list is good. Every instance watches it, each second.
const RUNNERS_TTL: Duration = Duration::from_secs(3);
/// How long the list of the organization's repositories is good.
const REPOSITORIES_TTL: Duration = Duration::from_mins(5);
/// The runs or repositories that are read at the same time. More at once can hit GitHub's limit for bursts.
const PARALLEL_READS: usize = 5;

/// A client for one account on GitHub.
pub struct GitHubClient {
    credentials: GitHubCredentials,
    actions: String,
    transport: Transport,
    runners: SharedList<Runner>,
    /// The names of the repositories in the organization, the last changed first.
    repositories: SharedList<String>,
}

impl GitHubClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: GitHubCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(style) = Style::github(token) else {
            return Err(Error::Unauthorized { forge: ForgeId::GitHub });
        };
        Ok(Self {
            actions: credentials.actions_path(),
            credentials,
            transport: Transport::new(http, style),
            runners: SharedList::new(RUNNERS_TTL),
            repositories: SharedList::new(REPOSITORIES_TTL),
        })
    }

    pub(super) const fn credentials(&self) -> &GitHubCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    pub(super) const fn http(&self) -> &ForgeHttp {
        self.transport.http()
    }

    pub(super) fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.transport.rate_limit()
    }

    /// Makes a token that runners of the scope register with for an hour. It also shows whether the account's token has
    /// the permission to manage runners: it registers nothing.
    ///
    /// # Errors
    /// [`Error`] when GitHub gives none.
    pub async fn fetch_registration_token(&self) -> Result<RegistrationToken, Error> {
        let path = format!("{}/runners/registration-token", self.actions);
        let body = self.send(Method::POST, &path).await?;
        let answer: Registration = decode(ForgeId::GitHub, "registration-token", &body)?;
        self.services().redactor.register_registration_secret(&answer.token);
        Ok(answer.into_token())
    }

    /// Every runner, at most three seconds old.
    pub(super) async fn runners(&self) -> Result<Vec<ForgeRunner>, Error> {
        let runners = self.runners.get(&*self.services().clock, self.read_runners()).await?;
        Ok(runners.into_iter().map(Into::into).collect())
    }

    /// Has the next [`runners`](Self::runners) ask GitHub.
    pub(super) fn forget_runners(&self) {
        self.runners.invalidate();
    }

    pub(super) async fn delete_runner(&self, id: i64) -> Result<(), Error> {
        let deleted = self
            .send(Method::DELETE, &format!("{}/runners/{id}", self.actions))
            .await;
        // Also after a failure: it may have come after GitHub removed the runner.
        self.forget_runners();
        deleted.map(drop)
    }

    async fn read_runners(&self) -> Result<Vec<Runner>, Error> {
        let mut found = Vec::new();
        for page in pagination::PAGES {
            let path = format!("{}/runners?per_page={PAGE_SIZE}&page={page}", self.actions);
            let RunnerPage { total_count, runners } = self.get("runners", &path).await?;
            let is_last = runners.is_empty();
            found.extend(runners);
            if is_last || usize::try_from(total_count).unwrap_or_default() <= found.len() {
                break;
            }
        }
        Ok(found)
    }

    /// Reads the JSON at `path`. `what` names it in an error.
    async fn get<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<T, Error> {
        decode(ForgeId::GitHub, what, &self.send(Method::GET, path).await?)
    }

    async fn send(&self, method: Method, path: &str) -> Result<Vec<u8>, Error> {
        self.transport.send(method, self.url(path), MAX_RESPONSE_BYTES).await
    }

    /// `path` with its query, both encoded.
    pub(super) fn url(&self, path: &str) -> Url {
        let mut url = self.credentials.api.clone();
        let (path, query) = path
            .split_once('?')
            .map_or((path, None), |(path, query)| (path, Some(query)));
        url.set_path(&format!("{}{path}", url.path().trim_end_matches('/')));
        url.set_query(query);
        url
    }
}
