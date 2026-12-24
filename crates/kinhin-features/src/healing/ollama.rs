//! The requests to an Ollama server. `OllamaClient.swift`.

use std::cmp::Ordering;
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::Ollama;
use kinhin_core::redact::LogRedactor;
use reqwest::redirect::Policy;
use reqwest::{Client, Response, Url};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::Value;

use super::{Error, Limits};

/// The most bytes of an answer. A model's is a few KB, and so is the list of the models.
const MAX_RESPONSE_BYTES: usize = 8 << 20;

/// One server. Copies share their connections.
#[derive(Clone)]
pub(super) struct Server {
    client: Client,
    host: Url,
    pub(super) keep_alive: String,
    pub(super) redactor: Arc<LogRedactor>,
    limits: Limits,
}

#[derive(Deserialize)]
struct Tags {
    models: Vec<Model>,
}

#[derive(Deserialize)]
struct Model {
    name: String,
}

#[derive(Deserialize)]
struct Version {
    version: String,
}

impl Server {
    /// The config was checked when it was read. It is checked again, because what is sent there are logs.
    pub(super) fn new(config: &Ollama, limits: Limits, redactor: Arc<LogRedactor>) -> Result<Self, Error> {
        let host = Url::parse(&config.host).ok().filter(may_get_logs).ok_or(Error::Host)?;
        let mut builder = Client::builder()
            .user_agent("Kinhin/1.0")
            .referer(false)
            // One would take the logs to wherever the server points.
            .redirect(Policy::none());
        if is_this_machine(&host) {
            // Nor may a proxy see them.
            builder = builder.no_proxy();
        }
        let server = |client| Self {
            client,
            host,
            keep_alive: config.keep_alive.clone(),
            redactor,
            limits,
        };
        builder.build().map(server).map_err(Error::Setup)
    }

    /// Whether the server has `model` and is new enough for it.
    pub(super) async fn has(&self, model: &str, minimum: &str) -> Result<bool, Error> {
        let tags: Tags = self.get("api/tags").await?;
        // Ollama lists a name without a tag as this.
        let full = if model.contains(':') {
            model.to_owned()
        } else {
            format!("{model}:latest")
        };
        if !tags.models.iter().any(|model| model.name == full) {
            return Ok(false);
        }
        let Version { version } = self.get("api/version").await?;
        Ok(compare(&version, minimum).is_ge())
    }

    async fn get<T: DeserializeOwned>(&self, path: &'static str) -> Result<T, Error> {
        self.send(self.client.get(self.url(path)), path, self.limits.probe)
            .await
    }

    /// Asks a model.
    pub(super) async fn ask<T: DeserializeOwned>(&self, path: &'static str, question: &Value) -> Result<T, Error> {
        let request = self.client.post(self.url(path));
        let request = request
            .header("Content-Type", "application/json")
            .body(question.to_string());
        self.send(request, path, self.limits.answer).await
    }

    fn url(&self, path: &str) -> Url {
        let mut url = self.host.clone();
        url.set_path(&format!("{}/{path}", self.host.path().trim_end_matches('/')));
        url
    }

    /// `limit` is for all of it: a server that sends a byte now and then does not get longer.
    async fn send<T: DeserializeOwned>(
        &self,
        request: reqwest::RequestBuilder,
        path: &'static str,
        limit: Duration,
    ) -> Result<T, Error> {
        let failed = |error: reqwest::Error| {
            if error.is_timeout() {
                Error::TimedOut(limit)
            } else {
                Error::Network(error.without_url())
            }
        };
        let answer = request.timeout(limit).send().await.map_err(failed)?;
        let status = answer.status();
        if !status.is_success() {
            let status = status.as_u16();
            return Err(Error::Status { status, path });
        }
        let body = read(answer).await.map_err(failed)?;
        let body = body.ok_or(Error::TooLarge(MAX_RESPONSE_BYTES))?;
        Ok(serde_json::from_slice(&body)?)
    }
}

/// The body, or `None` when it is too large.
async fn read(mut answer: Response) -> Result<Option<Vec<u8>>, reqwest::Error> {
    let mut body = Vec::new();
    while let Some(chunk) = answer.chunk().await? {
        if chunk.len() > MAX_RESPONSE_BYTES - body.len() {
            return Ok(None);
        }
        body.extend_from_slice(&chunk);
    }
    Ok(Some(body))
}

/// The rule of `healing.ollama.host`: logs cross a network encrypted or not at all.
fn may_get_logs(host: &Url) -> bool {
    let has_user = !host.username().is_empty() || host.password().is_some();
    let is_safe = host.scheme() == "https" || (host.scheme() == "http" && is_this_machine(host));
    is_safe && !has_user
}

fn is_this_machine(host: &Url) -> bool {
    matches!(host.host_str(), Some("localhost" | "127.0.0.1" | "[::1]"))
}

/// Compares versions such as `0.40.4` number by number. What follows a number, as in `4-rc1`, does not count.
fn compare(version: &str, other: &str) -> Ordering {
    let parts = |text: &str| -> Vec<u64> {
        let number = |part: &str| {
            let end = part.find(|character: char| !character.is_ascii_digit());
            let digits = part.get(..end.unwrap_or(part.len())).unwrap_or_default();
            digits.parse().unwrap_or_default()
        };
        let mut parts: Vec<_> = text.split('.').map(number).collect();
        // `0.40` is `0.40.0`.
        while parts.last() == Some(&0) {
            parts.pop();
        }
        parts
    };
    parts(version).cmp(&parts(other))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn versions_are_compared_by_their_numbers() {
        for (version, other, expected) in [
            ("0.40.4", "0.35.1", Ordering::Greater),
            ("0.35.1", "0.35.1", Ordering::Equal),
            ("0.35", "0.35.0", Ordering::Equal),
            ("0.5.0-rc1", "0.5.0", Ordering::Equal),
            ("0.9.9", "0.10", Ordering::Less),
            ("nonsense", "0.5.0", Ordering::Less),
            ("1", "0.5.0", Ordering::Greater),
        ] {
            assert_eq!(compare(version, other), expected, "{version} {other}");
        }
    }

    /// `OllamaHostValidationTests`
    #[test]
    fn logs_only_go_to_this_machine_or_over_https() {
        let may = |host: &str| Url::parse(host).is_ok_and(|host| may_get_logs(&host));
        for host in [
            "http://127.0.0.1:11434",
            "HTTP://LOCALHOST:11434",
            "http://[::1]:11434",
            "https://ollama.example.com",
            "https://[2001:db8::1]:11434",
        ] {
            assert!(may(host), "{host}");
        }
        for host in [
            "http://127.0.0.1.evil.com",
            "http://localhost.evil.com",
            "http://localhost@evil.com",
            "http://127.0.0.1:80@evil.com",
            "https://user:pass@ollama.example.com",
            "https://:pass@ollama.example.com",
            "http://user@127.0.0.1:11434",
            "http://0.0.0.0:11434",
            "http://[::ffff:127.0.0.1]:11434",
            "http://10.0.0.5:11434",
            "ftp://127.0.0.1",
            "file:///tmp/ollama",
            "127.0.0.1:11434",
            "http://",
        ] {
            assert!(!may(host), "{host}");
        }
    }
}
