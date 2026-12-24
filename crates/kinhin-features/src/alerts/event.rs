//! One message. `AlertEvent.swift` and `WebhookSink.request`.

use std::time::SystemTime;

use kinhin_config::{AlertSeverity, WebhookFormat};
use kinhin_domain::{DateError, RedactedText, Timestamp};
use serde_json::json;

/// Whether a problem is there.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum State {
    /// It is.
    Firing,
    /// It is over.
    Resolved,
}

impl State {
    const fn as_str(self) -> &'static str {
        match self {
            Self::Firing => "firing",
            Self::Resolved => "resolved",
        }
    }
}

/// What a webhook is told.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Event {
    /// What it is about, as in the status: `disk` or `queue:main`.
    pub source: String,
    /// How bad it is.
    pub severity: AlertSeverity,
    /// Whether it is still so.
    pub state: State,
    /// What is wrong, without secrets.
    pub message: RedactedText,
    /// The name of this machine.
    pub host: String,
    /// When kinhin saw it.
    pub at: SystemTime,
}

/// What the engine tries again by itself is a warning; everything else needs a person. `AlertSeverity.of`.
pub(super) fn severity_of(source: &str) -> AlertSeverity {
    match source {
        "spawn-backoff" | "orphans" | "image-update" => AlertSeverity::Warning,
        _ => AlertSeverity::Critical,
    }
}

/// What is posted.
#[derive(Debug, PartialEq, Eq)]
pub(super) struct Request {
    pub(super) body: String,
    pub(super) content_type: &'static str,
    /// The `Title` of the message, for a service that has one.
    pub(super) title: Option<&'static str>,
}

impl Event {
    /// One line for a chat.
    fn summary(&self) -> String {
        let Self { host, source, .. } = self;
        let what = match self.state {
            State::Firing => self.severity.as_str(),
            State::Resolved => State::Resolved.as_str(),
        };
        format!("[kinhin {host}] {what} — {source}: {}", self.message.as_str())
    }

    /// The message as `format` wants it. It can quote what a forge answered, so it must not call a channel or look like a
    /// link in a chat.
    pub(super) fn request(&self, format: WebhookFormat) -> Result<Request, DateError> {
        let document = match format {
            WebhookFormat::Generic => json!({
                "host": self.host,
                "message": self.message.as_str(),
                "severity": self.severity.as_str(),
                "source": self.source,
                "state": self.state.as_str(),
                "timestamp": timestamp(self.at)?.to_iso8601(),
            }),
            WebhookFormat::Slack => json!({"text": without_markup(&self.summary())}),
            WebhookFormat::Discord => json!({"content": self.summary(), "allowed_mentions": {"parse": []}}),
            WebhookFormat::Ntfy => {
                return Ok(Request {
                    body: self.summary(),
                    content_type: "text/plain; charset=utf-8",
                    title: Some("kinhin"),
                });
            }
        };
        Ok(Request {
            body: document.to_string(),
            content_type: "application/json",
            title: None,
        })
    }
}

fn timestamp(at: SystemTime) -> Result<Timestamp, DateError> {
    let since = at.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default();
    Timestamp::from_unix_seconds(since.as_secs_f64())
}

/// Slack reads `<!channel>` and `<url|text>`; escaped they stay text.
fn without_markup(text: &str) -> String {
    text.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use kinhin_domain::Redactor;
    use serde_json::Value;

    use super::*;

    struct Hides;

    impl Redactor for Hides {
        fn redact(&self, text: &str) -> String {
            text.replace("s3cr3t", "[REDACTED]")
        }
    }

    fn event(state: State, message: &str) -> Event {
        Event {
            source: "queue:main".to_owned(),
            severity: AlertSeverity::Critical,
            state,
            message: RedactedText::new(message, &Hides),
            host: "mini".to_owned(),
            at: SystemTime::UNIX_EPOCH + Duration::from_millis(1_500),
        }
    }

    fn document(event: &Event, format: WebhookFormat) -> Value {
        let request = event.request(format).unwrap();
        assert_eq!((request.content_type, request.title), ("application/json", None));
        serde_json::from_str(&request.body).unwrap()
    }

    /// `WebhookSinkTests.testPresetBodies` and `testGenericBodyAndBearerHeader`
    #[test]
    fn each_service_gets_its_own_form() {
        let firing = event(State::Firing, "full of s3cr3t");
        let expected = json!({
            "source": "queue:main", "severity": "critical", "state": "firing", "message": "full of [REDACTED]",
            "host": "mini", "timestamp": "1970-01-01T00:00:01Z",
        });
        assert_eq!(document(&firing, WebhookFormat::Generic), expected);
        let line = "[kinhin mini] critical — queue:main: full of [REDACTED]";
        assert_eq!(document(&firing, WebhookFormat::Slack), json!({"text": line}));
        let expected = json!({"content": line, "allowed_mentions": {"parse": []}});
        assert_eq!(document(&firing, WebhookFormat::Discord), expected);
        let ntfy = firing.request(WebhookFormat::Ntfy).unwrap();
        assert_eq!((ntfy.body.as_str(), ntfy.title), (line, Some("kinhin")));
        assert_eq!(ntfy.content_type, "text/plain; charset=utf-8");

        let resolved = event(State::Resolved, "no longer raised");
        let line = "[kinhin mini] resolved — queue:main: no longer raised";
        assert_eq!(document(&resolved, WebhookFormat::Slack), json!({"text": line}));
        assert_eq!(document(&resolved, WebhookFormat::Generic)["state"], "resolved");
    }

    /// `WebhookSinkTests.testAForgesTextCannotMentionOrLinkInChat`
    #[test]
    fn the_text_of_a_forge_calls_nobody() {
        let hostile = event(State::Firing, "403: <!channel> <https://evil.example|Sign in> a && b");
        let text = document(&hostile, WebhookFormat::Slack);
        let expected = "[kinhin mini] critical — queue:main: 403: &lt;!channel&gt; &lt;https://evil.example|Sign in&gt; \
                        a &amp;&amp; b";
        assert_eq!(text, json!({"text": expected}));
    }

    #[test]
    fn a_date_that_is_none_is_an_error() {
        let mut event = event(State::Firing, "full");
        event.at = SystemTime::UNIX_EPOCH + Duration::from_secs(300_000_000_001);
        assert_eq!(event.request(WebhookFormat::Generic), Err(DateError::OutOfRange));
        assert!(event.request(WebhookFormat::Slack).is_ok());
    }

    #[test]
    fn what_kinhin_tries_again_is_only_a_warning() {
        for (source, severity) in [
            ("spawn-backoff", AlertSeverity::Warning),
            ("orphans", AlertSeverity::Warning),
            ("image-update", AlertSeverity::Warning),
            ("disk", AlertSeverity::Critical),
            ("queue:main", AlertSeverity::Critical),
        ] {
            assert_eq!(severity_of(source), severity, "{source}");
        }
    }
}
