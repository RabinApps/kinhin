//! The message of `kinhin alerts test`. `AlertDelivery.sendTest`.

use std::time::SystemTime;

use kinhin_config::{AlertSeverity, Webhook};
use kinhin_domain::{RedactedText, Redactor};
use reqwest::Url;

use super::{Delivery, Event, State};

/// What came of a test.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Trial {
    /// One line for each webhook. It can have a secret only where an error has one.
    pub lines: Vec<String>,
    /// Whether every webhook took the message.
    pub arrived: bool,
}

/// Sends a test message from `host` to each of `webhooks`, whatever events they ask for: it is about their addresses. All
/// of them are tried.
pub async fn send_test(
    webhooks: impl Iterator<Item = &Webhook> + Send,
    delivery: &dyn Delivery,
    redactor: &(dyn Redactor + Sync),
    host: String,
    at: SystemTime,
) -> Trial {
    let event = Event {
        source: "test".to_owned(),
        severity: AlertSeverity::Warning,
        state: State::Firing,
        message: RedactedText::new("test alert from kinhin", redactor),
        host,
        at,
    };
    let mut trial = Trial {
        lines: Vec::new(),
        arrived: true,
    };
    for webhook in webhooks {
        let name = &webhook.name;
        let line = match delivery.deliver(webhook, &event).await {
            Ok(()) => format!("test alert sent to {name} ({})", endpoint(&webhook.url)),
            Err(error) => {
                trial.arrived = false;
                format!("{name}: {error}")
            }
        };
        trial.lines.push(line);
    }
    trial
}

/// Only the scheme and the host of `url`: its path is often its secret.
fn endpoint(url: &str) -> String {
    let url = Url::parse(url).ok();
    let shown = url.and_then(|url| url.host_str().map(|host| format!("{}://{host}", url.scheme())));
    shown.unwrap_or_else(|| "?".to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_address_is_shown_without_its_secret() {
        assert_eq!(
            endpoint("https://me:pw@hooks.example.com:1/T1/s3cr3t?k=1"),
            "https://hooks.example.com"
        );
        assert_eq!(endpoint("no address"), "?");
        assert_eq!(endpoint("data:text"), "?");
    }
}
