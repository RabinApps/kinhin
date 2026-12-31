//! One pipeline for the requests of every REST client: its headers, the retries, and what each status means. Ported from
//! `ForgeTransport.swift`. The clients build URLs, follow pages and read JSON themselves.

use std::sync::PoisonError;

use kinhin_core::telemetry::{Attributes, Counter, attribute};
use kinhin_domain::{ForgeId, ForgeRateLimit, RedactedText};
use reqwest::header::{ACCEPT, CONTENT_LENGTH, CONTENT_TYPE, ETAG, HeaderMap, HeaderName, HeaderValue, IF_NONE_MATCH};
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

/// A request that may be sent more than once.
pub(crate) struct Call {
    method: Method,
    url: Url,
    limit: usize,
    accept: Option<&'static str>,
    json: Option<String>,
    header: Option<(HeaderName, HeaderValue)>,
    is_held_open: bool,
}

impl Call {
    /// The body of the answer may have at most `limit` bytes.
    pub(crate) const fn new(method: Method, url: Url, limit: usize) -> Self {
        Self {
            method,
            url,
            limit,
            accept: None,
            json: None,
            header: None,
            is_held_open: false,
        }
    }

    /// Asks for the media type `accept` instead of the one the forge is usually asked for.
    pub(crate) const fn accepting(mut self, accept: &'static str) -> Self {
        self.accept = Some(accept);
        self
    }

    /// Sends `json` along.
    pub(crate) fn with_json(mut self, json: String) -> Self {
        self.json = Some(json);
        self
    }

    /// Sends one more header.
    pub(crate) fn with_header(mut self, name: HeaderName, value: HeaderValue) -> Self {
        self.header = Some((name, value));
        self
    }

    /// The server holds the answer back until it has something to say. A failed connection is then the caller's to
    /// judge: it is how a wait without news can end.
    pub(crate) const fn held_open(mut self) -> Self {
        self.is_held_open = true;
        self
    }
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
        let answer = self.call(Call::new(method, url, limit)).await?;
        Ok(answer.body)
    }

    /// The same for any request, with the headers of the answer.
    pub(crate) async fn call(&self, call: Call) -> Result<Answer, Error> {
        let mut headers = self.style.headers.clone();
        if let Some(accept) = call.accept {
            headers.insert(ACCEPT, HeaderValue::from_static(accept));
        }
        if call.json.is_some() {
            headers.insert(CONTENT_TYPE, HeaderValue::from_static("application/json"));
        } else if call.method == Method::POST {
            // Without it GitHub refuses a request that has no body.
            headers.insert(CONTENT_LENGTH, HeaderValue::from_static("0"));
        }
        headers.extend(call.header.clone());
        let attempt = || self.attempt(&headers, &call);
        retry::run(&*self.http.services.pacer, self.style.retries, attempt).await
    }

    async fn attempt(&self, headers: &HeaderMap, call: &Call) -> Result<Answer, Failure> {
        let Call { method, url, limit, .. } = call;
        let client = if call.is_held_open {
            &self.http.patient
        } else {
            &self.http.client
        };
        let request = client.request(method.clone(), url.clone());
        let mut request = request.headers(headers.clone());
        if let Some(json) = &call.json {
            request = request.body(json.clone());
        }
        let read_before = self.style.read_before.as_ref().filter(|_| *method == Method::GET);
        let known = read_before.and_then(|cache| cache.get(url.as_str()));
        if let Some(known) = &known {
            request = request.header(IF_NONE_MATCH, known.etag.clone());
        }
        let mut answer = self.exchange(request, *limit).await.map_err(|error| Failure {
            // A server that sends too much will do it again.
            retry: if call.is_held_open || matches!(error, Error::TooLarge { .. }) {
                Retry::Never
            } else {
                Retry::Backoff
            },
            error,
        })?;
        if self.style.shows_sign_in && is_sign_in(&answer) {
            return Err(Failure {
                retry: Retry::Never,
                error: Error::Unauthorized {
                    forge: self.style.forge,
                },
            });
        }
        self.style.note_budget(&answer.headers);
        if let Some(known) = known.filter(|_| answer.status == StatusCode::NOT_MODIFIED) {
            answer.body = known.body.to_vec();
            return Ok(answer);
        }
        if answer.status.is_success() {
            if let Some((cache, etag)) = read_before.zip(answer.headers.get(ETAG)) {
                cache.store(url.as_str(), etag.clone(), &answer.body);
            }
            return Ok(answer);
        }
        Err(Failure {
            retry: retry::after_status(answer.status, &answer.headers, self.http.services.clock.wall()),
            error: self.refusal(url, &answer),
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
        let answer = answer(request, limit).await;
        let status = answer
            .as_ref()
            .ok()
            .and_then(Option::as_ref)
            .map(|answer| answer.status);
        self.count(status);
        let answer =
            answer.map_err(|source| Error::network(self.style.forge, source, &*self.http.services.redactor))?;
        answer.ok_or(Error::TooLarge { limit })
    }

    /// Counts a request by what came back. `ForgeRequestMetrics.swift`
    fn count(&self, status: Option<StatusCode>) {
        let class = status.map_or_else(|| "error".to_owned(), |status| format!("{}xx", status.as_u16() / 100));
        let attributes = Attributes::from([
            (attribute::FORGE, self.style.forge.as_str().to_owned()),
            (attribute::STATUS_CLASS, class),
        ]);
        let telemetry = self.http.services.log.telemetry();
        telemetry.count(Counter::ForgeRequests, attributes);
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

/// Whether a server that signs people in sent its page for that, or the way there. That is on another host, where the
/// request did not follow.
fn is_sign_in(answer: &Answer) -> bool {
    let kind = answer.headers.get(CONTENT_TYPE).and_then(|kind| kind.to_str().ok());
    let is_page = kind.is_some_and(|kind| kind.to_lowercase().contains("text/html"));
    match answer.status.as_u16() {
        203 | 301 | 302 | 303 | 307 | 308 => true,
        _ => answer.status.is_success() && is_page,
    }
}

/// The answer to `request`; `None` when its body has more than `limit` bytes.
pub(crate) async fn answer(request: RequestBuilder, limit: usize) -> Result<Option<Answer>, reqwest::Error> {
    let mut response = request.send().await?;
    let status = response.status();
    let headers = std::mem::take(response.headers_mut());
    let body = body::read(response, limit).await?;
    Ok(body.map(|body| Answer { status, headers, body }))
}
