//! The log of a job.

use kinhin_domain::{ForgeId, RedactedText};
use reqwest::header::LOCATION;
use reqwest::{StatusCode, Url};

use super::GitHubClient;
use super::repositories::checked;
use crate::Error;
use crate::http::Answer;

/// The most bytes of a log. GitHub's own limit is far below.
const MAX_LOG_BYTES: usize = 64 << 20;

impl GitHubClient {
    /// The log of a job as far as there is one; `None` while there is none, and when it is no longer kept.
    ///
    /// GitHub answers with a signed address on another server. It is asked without the token: the signature is enough,
    /// and the token is only for GitHub.
    pub(in crate::github) async fn job_log(&self, repository: &str, id: i64) -> Result<Option<String>, Error> {
        let url = self.url(&format!("/repos/{}/actions/jobs/{id}/logs", checked(repository)?));
        let answer = self.transport.get_unredirected(url.clone(), MAX_LOG_BYTES).await?;
        if !answer.status.is_redirection() {
            return found(answer).map_err(|answer| self.transport.refusal(&url, &answer));
        }
        let Some(address) = signed_address(&url, &answer) else {
            return Err(self.log_failure(answer.status, "log redirect without an https location"));
        };
        let log = self.transport.get_without_token(address, MAX_LOG_BYTES).await?;
        // The other server's text would say nothing about GitHub.
        found(log).map_err(|answer| self.log_failure(answer.status, "log download failed"))
    }

    fn log_failure(&self, status: StatusCode, why: &str) -> Error {
        Error::Http {
            forge: ForgeId::GitHub,
            status: status.as_u16(),
            body: RedactedText::new(why, &*self.services().redactor),
        }
    }
}

/// The log in `answer`, or the answer when it is a failure.
fn found(answer: Answer) -> Result<Option<String>, Answer> {
    match answer.status {
        StatusCode::OK => Ok(Some(String::from_utf8_lossy(&answer.body).into_owned())),
        StatusCode::NOT_FOUND | StatusCode::GONE => Ok(None),
        _ => Err(answer),
    }
}

/// Where the log is. Never over plain http, unless the forge itself is reached that way.
fn signed_address(api: &Url, answer: &Answer) -> Option<Url> {
    let location = answer.headers.get(LOCATION)?.to_str().ok()?;
    let address = Url::parse(location).ok()?;
    (address.scheme() == "https" || address.scheme() == api.scheme()).then_some(address)
}
