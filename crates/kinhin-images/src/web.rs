//! Asking release feeds and registries.

use std::error::Error as StdError;
use std::time::Duration;

use reqwest::header::HeaderMap;
use reqwest::redirect::Policy;
use reqwest::{Client, Method, Request, Response, StatusCode, Url};

const TIMEOUT: Duration = Duration::from_secs(15);
/// Far more than any answer that is of use here.
const MAX_BODY: usize = 4 << 20;
/// The most redirects a request follows.
const MAX_REDIRECTS: usize = 10;

/// An answer of any status.
pub(crate) struct Answer {
    pub(crate) status: StatusCode,
    pub(crate) headers: HeaderMap,
    /// As far as it was read: at most [`MAX_BODY`], and more is no JSON anyway.
    pub(crate) body: Vec<u8>,
}

/// Sends one request. The error is a text, with all its causes and without the address.
pub(crate) async fn ask(method: Method, url: &str, headers: HeaderMap) -> Result<Answer, String> {
    read(method, url, headers)
        .await
        .map_err(|error| causes(&error.without_url()))
}

async fn read(method: Method, url: &str, headers: HeaderMap) -> Result<Answer, reqwest::Error> {
    let (client, request) = request(method, url, headers)?;
    let mut response: Response = client.execute(request).await?;
    let mut answer = Answer {
        status: response.status(),
        headers: std::mem::take(response.headers_mut()),
        body: Vec::new(),
    };
    while answer.body.len() < MAX_BODY
        && let Some(chunk) = response.chunk().await?
    {
        answer.body.extend_from_slice(&chunk);
    }
    Ok(answer)
}

fn request(method: Method, url: &str, headers: HeaderMap) -> Result<(Client, Request), reqwest::Error> {
    let client = Client::builder()
        .user_agent("Kinhin/1.0")
        // Another crate turns HTTP/2 on, for telemetry.
        .http1_only()
        .timeout(TIMEOUT)
        .redirect(redirects())
        .build();
    client.and_then(|client| {
        let request = client.request(method, url).headers(headers).build();
        request.map(|request| (client, request))
    })
}

fn redirects() -> Policy {
    Policy::custom(|attempt| {
        if stays(attempt.previous(), attempt.url()) {
            attempt.follow()
        } else {
            attempt.error("redirected to another server")
        }
    })
}

/// Whether a request that went to `before` may go on to `next`: on the same server only, so a feed cannot send it
/// somewhere else.
fn stays(before: &[Url], next: &Url) -> bool {
    before.len() <= MAX_REDIRECTS && before.iter().all(|url| url.origin() == next.origin())
}

/// `reqwest` says only that sending failed; the reason is further down.
fn causes(error: &reqwest::Error) -> String {
    let first: &(dyn StdError + 'static) = error;
    let chain = std::iter::successors(Some(first), |error| (*error).source());
    chain.map(ToString::to_string).collect::<Vec<_>>().join(": ")
}
