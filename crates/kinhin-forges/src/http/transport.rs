//! One pipeline for the requests of every REST client: its headers, the retries, and what each status means. Ported from
//! `ForgeTransport.swift`. The clients build URLs, follow pages and read JSON themselves.

use kinhin_domain::{ForgeId, RedactedText, Secret};
use reqwest::header::{ACCEPT, AUTHORIZATION, HeaderMap, HeaderName, HeaderValue};
use reqwest::{Method, StatusCode, Url};
use tokio::sync::Semaphore;

use super::retry::{self, Failure, Retry};
use super::{ForgeHttp, body};
use crate::Error;

/// The most bytes of any answer. A page of runs or jobs is well under 1 MB.
pub(crate) const MAX_RESPONSE_BYTES: usize = 32 << 20;
/// The most requests one account has open at once, as many as Swift's `URLSession` opens to one host.
const MAX_REQUESTS: usize = 6;
/// How much of an error answer a message shows, in bytes.
const EXCERPT_BYTES: usize = 300;

/// The header a forge reads the token from.
pub(crate) struct Authorization {
    name: HeaderName,
    value: HeaderValue,
}

impl Authorization {
    /// `Authorization: token <token>`, for Gitea and Forgejo. `None` when the token holds characters no header can, such
    /// as a line break.
    pub(crate) fn gitea_token(token: &Secret<String>) -> Option<Self> {
        let mut value = HeaderValue::try_from(format!("token {}", token.expose())).ok()?;
        value.set_sensitive(true);
        Some(Self {
            name: AUTHORIZATION,
            value,
        })
    }
}

/// Sends the requests of one account.
pub(crate) struct Transport {
    http: ForgeHttp,
    forge: ForgeId,
    authorization: Authorization,
    /// Held while a request is open. Never closed.
    permits: Semaphore,
}

impl Transport {
    /// `forge` is the one the messages name.
    pub(crate) fn new(http: ForgeHttp, forge: ForgeId, authorization: Authorization) -> Self {
        Self {
            http,
            forge,
            authorization,
            permits: Semaphore::new(MAX_REQUESTS),
        }
    }

    pub(crate) const fn http(&self) -> &ForgeHttp {
        &self.http
    }

    /// Sends a request, again after a passing failure, and returns the body of the answer, which may have at most `limit`
    /// bytes.
    pub(crate) async fn send(&self, method: Method, url: Url, limit: usize) -> Result<Vec<u8>, Error> {
        let pacer = &*self.http.services.pacer;
        retry::run(pacer, || self.attempt(&method, &url, limit)).await
    }

    async fn attempt(&self, method: &Method, url: &Url, limit: usize) -> Result<Vec<u8>, Failure> {
        let _permit = self.permits.acquire().await;
        let (status, headers, body) = self.exchange(method, url, limit).await.map_err(|source| Failure {
            error: Error::network(self.forge, source, &*self.http.services.redactor),
            retry: Retry::Backoff,
        })?;
        let Some(body) = body else {
            // A server that sends too much will do it again.
            return Err(Failure {
                error: Error::TooLarge { limit },
                retry: Retry::Never,
            });
        };
        if status.is_success() {
            return Ok(body);
        }
        Err(Failure {
            error: self.refusal(status, url, &body),
            retry: retry::after_status(status, &headers, self.http.services.clock.wall()),
        })
    }

    async fn exchange(
        &self,
        method: &Method,
        url: &Url,
        limit: usize,
    ) -> Result<(StatusCode, HeaderMap, Option<Vec<u8>>), reqwest::Error> {
        let request = self
            .http
            .client
            .request(method.clone(), url.clone())
            .header(self.authorization.name.clone(), self.authorization.value.clone())
            .header(ACCEPT, "application/json");
        let mut response = request.send().await?;
        let status = response.status();
        let headers = std::mem::take(response.headers_mut());
        Ok((status, headers, body::read(response, limit).await?))
    }

    /// What a status that is no success means. The body can be a whole error page, or quote the token.
    fn refusal(&self, status: StatusCode, url: &Url, body: &[u8]) -> Error {
        let forge = self.forge;
        let excerpt = || {
            let redactor = &*self.http.services.redactor;
            RedactedText::new(&redactor.excerpt(body, EXCERPT_BYTES), redactor)
        };
        match status {
            StatusCode::UNAUTHORIZED => Error::Unauthorized { forge },
            StatusCode::FORBIDDEN => Error::Forbidden { forge, why: excerpt() },
            StatusCode::NOT_FOUND => Error::NotFound {
                forge,
                what: url.path().to_owned(),
            },
            _ => Error::Http {
                forge,
                status: status.as_u16(),
                body: excerpt(),
            },
        }
    }
}
