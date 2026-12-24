//! What sets the requests of one forge apart from those of another.

use std::sync::{Mutex, PoisonError};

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
    /// The API budget that the last answer reported.
    pub(super) rate_limit: Mutex<Option<ForgeRateLimit>>,
}

impl Style {
    /// `Authorization: token <token>`, for Gitea and Forgejo. `None` when the token holds characters no header can,
    /// such as a line break.
    pub(crate) fn gitea(forge: ForgeId, token: &Secret<String>) -> Option<Self> {
        let accept = (ACCEPT, HeaderValue::from_static("application/json"));
        Some(Self {
            forge,
            headers: HeaderMap::from_iter([(AUTHORIZATION, credential("token", token)?), accept]),
            retries: 2,
            excerpt_bytes: 300,
            read_before: None,
            rate_limit: Mutex::default(),
        })
    }

    /// `Authorization: Bearer <token>` and the version of the API. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn github(token: &Secret<String>) -> Option<Self> {
        let headers = [
            (AUTHORIZATION, credential("Bearer", token)?),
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
            rate_limit: Mutex::default(),
        })
    }

    /// `Authorization: Bearer <token>`, for Buildkite. `None` as for [`gitea`](Self::gitea).
    pub(crate) fn buildkite(token: &Secret<String>) -> Option<Self> {
        let accept = (ACCEPT, HeaderValue::from_static("application/json"));
        Some(Self {
            forge: ForgeId::Buildkite,
            headers: HeaderMap::from_iter([(AUTHORIZATION, credential("Bearer", token)?), accept]),
            retries: 2,
            excerpt_bytes: 300,
            read_before: None,
            rate_limit: Mutex::default(),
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
