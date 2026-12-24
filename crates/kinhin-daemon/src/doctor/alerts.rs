//! The webhooks: `DoctorReport+Alerts.swift`.

use kinhin_config::{Alerts, Webhook};
use kinhin_schema::rpc::{DoctorReplyAlerts, DoctorReplyAlertsWebhook};

use super::{TokenFindings, TokenState};

/// Nothing while `alerts.enabled` is off. A webhook whose token is not there cannot be told anything.
pub(super) fn section(alerts: &Alerts, tokens: &TokenFindings) -> Option<DoctorReplyAlerts> {
    let webhooks: Vec<_> = alerts.webhooks.iter().map(|webhook| row(webhook, tokens)).collect();
    alerts.enabled.then(|| DoctorReplyAlerts {
        enabled: true,
        ok: webhooks.iter().all(|webhook| webhook.ok),
        webhooks,
    })
}

fn row(webhook: &Webhook, tokens: &TokenFindings) -> DoctorReplyAlertsWebhook {
    let item = tokens.item;
    let state = webhook
        .headers_keychain
        .as_ref()
        .map(|name| (name, tokens.alerts.get(name)));
    let (token_stored, problem, fix) = match state {
        None => (None, None, None),
        Some((_, Some(TokenState::Stored))) => (Some(true), None, None),
        Some((name, Some(TokenState::Unreadable(why)))) => (
            None,
            Some(format!("the {item} '{name}' could not be read: {why}")),
            None,
        ),
        Some((name, Some(TokenState::Missing) | None)) => {
            let problem = format!("no {item} '{name}' holds the webhook's token");
            (
                Some(false),
                Some(problem),
                Some(format!("kinhin alerts set-token {name}")),
            )
        }
    };
    let events = webhook.events.as_ref();
    DoctorReplyAlertsWebhook {
        endpoint: endpoint(&webhook.url),
        events: events.map(|kinds| kinds.iter().map(|kind| kind.as_str().to_owned()).collect()),
        fix,
        format: webhook.format.as_str().to_owned(),
        name: webhook.name.clone(),
        ok: problem.is_none(),
        problem,
        token_stored,
    }
}

/// The scheme and the host of `url`. What follows is often the secret of the webhook, and so is a user in front.
fn endpoint(url: &str) -> Option<String> {
    let (scheme, rest) = url.split_once("://")?;
    let host = rest.split(['/', '?', '#']).next().unwrap_or_default();
    let host = host.rsplit_once('@').map_or(host, |(_, host)| host);
    Some(format!("{scheme}://{host}"))
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use kinhin_config::{AlertEventKind, WebhookFormat};
    use serde_json::json;

    use super::*;

    fn webhook(token: Option<&str>) -> Webhook {
        Webhook {
            name: "ops".to_owned(),
            url: "https://me:pw@hooks.example.com:8443/T1/secret?x=1".to_owned(),
            format: WebhookFormat::Slack,
            headers_keychain: token.map(str::to_owned),
            min_severity: None,
            events: None,
            notify_on_resolve: None,
        }
    }

    fn check(webhook: Webhook) -> (bool, serde_json::Value) {
        let tokens = TokenFindings {
            place: "the token file",
            item: "file entry",
            accounts: BTreeMap::new(),
            forges: BTreeMap::new(),
            alerts: BTreeMap::from([
                ("good".to_owned(), TokenState::Stored),
                ("gone".to_owned(), TokenState::Missing),
                ("locked".to_owned(), TokenState::Unreadable("no access".to_owned())),
            ]),
        };
        let alerts = Alerts {
            enabled: true,
            webhooks: vec![webhook],
            ..Alerts::default()
        };
        let off = Alerts {
            enabled: false,
            ..alerts.clone()
        };
        assert_eq!(section(&off, &tokens), None);
        let found = section(&alerts, &tokens).unwrap();
        (found.ok, serde_json::to_value(&found.webhooks[0]).unwrap())
    }

    #[test]
    fn a_webhook_needs_its_token() {
        let row = json!({"name": "ops", "endpoint": "https://hooks.example.com:8443", "format": "slack", "ok": true});
        assert_eq!(check(webhook(None)), (true, row.clone()));
        let with = |more: serde_json::Value| {
            let mut row = row.clone();
            row.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
            row
        };
        assert_eq!(check(webhook(Some("good"))), (true, with(json!({"tokenStored": true}))));
        // One that nobody looked for is not there.
        for name in ["gone", "never-seen"] {
            let expected = with(json!({
                "ok": false, "tokenStored": false, "fix": format!("kinhin alerts set-token {name}"),
                "problem": format!("no file entry '{name}' holds the webhook's token"),
            }));
            assert_eq!(check(webhook(Some(name))), (false, expected));
        }
        let problem = "the file entry 'locked' could not be read: no access";
        let expected = with(json!({"ok": false, "problem": problem}));
        assert_eq!(check(webhook(Some("locked"))), (false, expected));

        let events = Some([AlertEventKind::Queue, AlertEventKind::Disk].into());
        let picky = Webhook {
            events,
            ..webhook(None)
        };
        assert_eq!(check(picky).1["events"], json!(["disk", "queue"]));
    }

    #[test]
    fn a_text_that_is_no_address_is_not_shown() {
        assert_eq!(endpoint("secret"), None);
        assert_eq!(endpoint("http://127.0.0.1:80").as_deref(), Some("http://127.0.0.1:80"));
    }
}
