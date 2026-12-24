//! What sets the requests of one forge apart from those of another.

use std::sync::{Mutex, PoisonError};

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::{ForgeId, ForgeRateLimit, Secret};
use reqwest::header::{ACCEPT, AUTHORIZATION, HeaderMap, HeaderName, HeaderValue};

use crate::cache::ConditionalCache;

/// How requests to one forge look, and what is kept of its answers.
pub(crate) struct Style {
    /// The forge that messages name.
    pub(super) forge: ForgeId,
    /// What every request carries.
    pub(super) headers: HeaderMap,
    /// Attempts after the first.
    pub(super) retries: u32,
    /// How much of an error answer a message shows, in bytes.
    pub(super) excerpt_bytes: usize,
    /// What was read before, for a forge that does not charge for an answer that did not change.
    pub(super) read_before: Option<ConditionalCache>,
    /// Whether the forge answers a token it does not take with its sign-in page, or the way there, instead of a 401.
    pub(super) shows_sign_in: bool,
    /// The API budget that the last answer reported.
    pub(super) rate_limit: Mutex<Option<ForgeRateLimit>>,
}

impl Style {
    /// `Authorization: token <token>`, for Gitea and Forgejo. `None` when the token holds characters no header can,
    /// such as a line break.
    pub(crate) fn gitea(forge: ForgeId, token: &Secret<String>) -> Option<Self> {
        credential("token", token).map(|credential| Self::json(forge, credential))
    }

    /// A forge that takes `credential` and answers with JSON.
    fn json(forge: ForgeId, credential: HeaderValue) -> Self {
        let accept = (ACCEPT, HeaderValue::from_static("application/json"));
        Self {
            forge,
            headers: HeaderMap::from_iter([(AUTHORIZATION, credential), accept]),
            retries: 2,
            excerpt_bytes: 300,
            read_before: None,
            shows_sign_in: false,
            rate_limit: Mutex::default(),
        }
    }

    /// `Authorization: Bearer <token>` and the version of the API. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn github(token: &Secret<String>) -> Option<Self> {
        Self::github_with("Bearer", token)
    }

    /// The same with a registration token of GitHub, for the request that turns it into a token of the Actions service.
    pub(crate) fn github_registration(token: &Secret<String>) -> Option<Self> {
        Self::github_with("RemoteAuth", token)
    }

    /// `Authorization: Bearer <token>`, for the Actions service of GitHub and its message queues.
    pub(crate) fn github_actions(token: &Secret<String>) -> Option<Self> {
        let accept = HeaderValue::from_static("application/json; api-version=6.0-preview");
        let mut style = Self::json(ForgeId::GitHub, credential("Bearer", token)?);
        style.headers.insert(ACCEPT, accept);
        style.retries = 3;
        style.excerpt_bytes = 500;
        Some(style)
    }

    fn github_with(scheme: &str, token: &Secret<String>) -> Option<Self> {
        let headers = [
            (AUTHORIZATION, credential(scheme, token)?),
            (ACCEPT, HeaderValue::from_static("application/vnd.github+json")),
            (
                HeaderName::from_static("x-github-api-version"),
                HeaderValue::from_static("2022-11-28"),
            ),
        ];
        Some(Self {
            forge: ForgeId::GitHub,
            headers: HeaderMap::from_iter(headers),
            retries: 3,
            excerpt_bytes: 500,
            read_before: Some(ConditionalCache::default()),
            shows_sign_in: false,
            rate_limit: Mutex::default(),
        })
    }

    /// `PRIVATE-TOKEN: <token>`. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn gitlab(token: &Secret<String>) -> Option<Self> {
        let mut value = HeaderValue::try_from(token.expose()).ok()?;
        value.set_sensitive(true);
        let headers = [
            (HeaderName::from_static("private-token"), value),
            (ACCEPT, HeaderValue::from_static("application/json")),
        ];
        Some(Self {
            forge: ForgeId::GitLab,
            headers: HeaderMap::from_iter(headers),
            retries: 2,
            excerpt_bytes: 300,
            read_before: None,
            shows_sign_in: false,
            rate_limit: Mutex::default(),
        })
    }

    /// `Authorization: Bearer <token>`, for Buildkite and Bitbucket. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn bearer(forge: ForgeId, token: &Secret<String>) -> Option<Self> {
        credential("Bearer", token).map(|credential| Self::json(forge, credential))
    }

    /// `Authorization: Token <token>`, for the API that Buildkite has for agents. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn buildkite_agents(token: &Secret<String>) -> Option<Self> {
        credential("Token", token).map(|credential| Self::json(ForgeId::Buildkite, credential))
    }

    /// HTTP Basic with the token as the password of nobody, for Azure DevOps. A token that no header can hold is refused
    /// here too, although Base64 would hide it: it cannot be a real one.
    pub(crate) fn azure_devops(token: &Secret<String>) -> Option<Self> {
        credential("", token)?;
        let encoded = Secret::new(BASE64_STANDARD.encode(format!(":{}", token.expose())));
        credential("Basic", &encoded).map(|credential| Self {
            shows_sign_in: true,
            ..Self::json(ForgeId::AzureDevOps, credential)
        })
    }

    /// Keeps the budget that `headers` report, if they do.
    pub(super) fn note_budget(&self, headers: &HeaderMap) {
        let budget = ForgeRateLimit::from_headers(|name| headers.get(name)?.to_str().ok());
        if budget.is_some() {
            *self.rate_limit.lock().unwrap_or_else(PoisonError::into_inner) = budget;
        }
    }
}

/// `<scheme> <token>`, which nothing prints.
fn credential(scheme: &str, token: &Secret<String>) -> Option<HeaderValue> {
    let mut value = HeaderValue::try_from(format!("{scheme} {}", token.expose())).ok()?;
    value.set_sensitive(true);
    Some(value)
}
