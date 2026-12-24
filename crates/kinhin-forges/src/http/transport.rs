//! One pipeline for the requests of every REST client: its headers, the retries, and what each status means. Ported from
//! `ForgeTransport.swift`. The clients build URLs, follow pages and read JSON themselves.

use std::sync::PoisonError;

use kinhin_domain::{ForgeId, ForgeRateLimit, RedactedText};
use reqwest::header::{ACCEPT, CONTENT_LENGTH, ETAG, HeaderMap, HeaderValue, IF_NONE_MATCH};
use reqwest::{Method, RequestBuilder, StatusCode, Url};
use tokio::sync::Semaphore;

use super::rate_limit::lifted_at;
use super::retry::{self, Failure, Retry};
use super::{ForgeHttp, Style, body};
use crate::Error;

/// The most bytes of any answer. A page of runs or jobs is well under 1 MB.
pub(crate) const MAX_RESPONSE_BYTES: usize = 32 << 20;
/// The most requests one account has open at once, as many as Swift's `URLSession` opens to one host.
const MAX_REQUESTS: usize = 6;

/// Sends the requests of one account.
pub(crate) struct Transport {
    http: ForgeHttp,
    style: Style,
    /// Held while a request is open. Never closed.
    permits: Semaphore,
}

/// An answer of any status.
pub(crate) struct Answer {
    pub(crate) status: StatusCode,
    pub(crate) headers: HeaderMap,
    pub(crate) body: Vec<u8>,
}

impl Transport {
    pub(crate) fn new(http: ForgeHttp, style: Style) -> Self {
        Self {
            http,
            style,
            permits: Semaphore::new(MAX_REQUESTS),
        }
    }

    pub(crate) const fn http(&self) -> &ForgeHttp {
        &self.http
    }

    /// The API budget that the last answer reported.
    pub(crate) fn rate_limit(&self) -> Option<ForgeRateLimit> {
        *self.style.rate_limit.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Sends a request, again after a passing failure, and returns the body of the answer, which may have at most `limit`
    /// bytes.
    pub(crate) async fn send(&self, method: Method, url: Url, limit: usize) -> Result<Vec<u8>, Error> {
        self.send_accepting(None, method, url, limit).await
    }

    /// The same, for an answer of the media type `accept` instead of the one the forge is usually asked for.
    pub(crate) async fn send_accepting(
        &self,
        accept: Option<&'static str>,
        method: Method,
        url: Url,
        limit: usize,
    ) -> Result<Vec<u8>, Error> {
        let mut headers = self.style.headers.clone();
        if let Some(accept) = accept {
            headers.insert(ACCEPT, HeaderValue::from_static(accept));
        }
        if method == Method::POST {
            // Without it GitHub refuses a request that has no body.
            headers.insert(CONTENT_LENGTH, HeaderValue::from_static("0"));
        }
        let attempt = || self.attempt(&headers, &method, &url, limit);
        retry::run(&*self.http.services.pacer, self.style.retries, attempt).await
    }

    async fn attempt(&self, headers: &HeaderMap, method: &Method, url: &Url, limit: usize) -> Result<Vec<u8>, Failure> {
        let request = self.http.client.request(method.clone(), url.clone());
        let mut request = request.headers(headers.clone());
        let read_before = self.style.read_before.as_ref().filter(|_| *method == Method::GET);
        let known = read_before.and_then(|cache| cache.get(url.as_str()));
        if let Some(known) = &known {
            request = request.header(IF_NONE_MATCH, known.etag.clone());
        }
        let Answer { status, headers, body } = self.exchange(request, limit).await.map_err(|error| Failure {
            // A server that sends too much will do it again.
            retry: if matches!(error, Error::TooLarge { .. }) {
                Retry::Never
            } else {
                Retry::Backoff
            },
            error,
        })?;
        self.style.note_budget(&headers);
        if let Some(known) = known.filter(|_| status == StatusCode::NOT_MODIFIED) {
            return Ok(known.body.to_vec());
        }
        if status.is_success() {
            if let Some((cache, etag)) = read_before.zip(headers.get(ETAG)) {
                cache.store(url.as_str(), etag.clone(), &body);
            }
            return Ok(body);
        }
        Err(Failure {
            retry: retry::after_status(status, &headers, self.http.services.clock.wall()),
            error: self.refusal(url, &Answer { status, headers, body }),
        })
    }

    /// Sends one GET and hands back whatever comes, also a redirect.
    pub(crate) async fn get_unredirected(&self, url: Url, limit: usize) -> Result<Answer, Error> {
        let request = self.http.unredirected.get(url).headers(self.style.headers.clone());
        self.exchange(request, limit).await
    }

    /// The same without the token, for an address on a server that is not the forge's.
    pub(crate) async fn get_without_token(&self, url: Url, limit: usize) -> Result<Answer, Error> {
        self.exchange(self.http.unredirected.get(url), limit).await
    }

    async fn exchange(&self, request: RequestBuilder, limit: usize) -> Result<Answer, Error> {
        let _permit = self.permits.acquire().await;
        let answer = answer(request, limit)
            .await
            .map_err(|source| Error::network(self.style.forge, source, &*self.http.services.redactor))?;
        answer.ok_or(Error::TooLarge { limit })
    }

    /// What a status that is no success means. The body can be a whole error page, or quote the token.
    pub(crate) fn refusal(&self, url: &Url, answer: &Answer) -> Error {
        let Style {
            forge, excerpt_bytes, ..
        } = self.style;
        let services = &self.http.services;
        let excerpt = || {
            let redactor = &*services.redactor;
            RedactedText::new(&redactor.excerpt(&answer.body, excerpt_bytes), redactor)
        };
        let lifted_at = || lifted_at(&answer.headers, services.clock.wall()).filter(|_| forge == ForgeId::GitHub);
        match answer.status {
            StatusCode::UNAUTHORIZED => Error::Unauthorized { forge },
            StatusCode::FORBIDDEN => match lifted_at() {
                Some(reset_at) => Error::RateLimited { forge, reset_at },
                None => Error::Forbidden { forge, why: excerpt() },
            },
            StatusCode::NOT_FOUND => Error::NotFound {
                forge,
                what: url.path().to_owned(),
            },
            status => Error::Http {
                forge,
                status: status.as_u16(),
                body: excerpt(),
            },
        }
    }
}

/// The answer to `request`; `None` when its body has more than `limit` bytes.
async fn answer(request: RequestBuilder, limit: usize) -> Result<Option<Answer>, reqwest::Error> {
    let mut response = request.send().await?;
    let status = response.status();
    let headers = std::mem::take(response.headers_mut());
    let body = body::read(response, limit).await?;
    Ok(body.map(|body| Answer { status, headers, body }))
}
