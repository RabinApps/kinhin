//! `alerts:`.

use std::collections::BTreeSet;

use kinhin_config::{AlertEventKind, AlertSeverity, Alerts, Webhook, WebhookFormat};

use crate::support::{assert_loads, assert_refused, config};

fn alerts(keys: &str) -> Alerts {
    config(&format!("alerts: {{{keys}}}")).alerts
}

fn webhook(name: &str, url: &str) -> Webhook {
    Webhook {
        name: name.to_owned(),
        url: url.to_owned(),
        format: WebhookFormat::Generic,
        headers_keychain: None,
        min_severity: None,
        events: None,
        notify_on_resolve: None,
    }
}

// Swift: AlertsConfigTests.testDefaultsAreOff, testFullBlock, testPerWebhookPolicyAndEvents.
#[test]
fn the_section_is_read_and_has_defaults() {
    let default = Alerts {
        enabled: false,
        webhooks: Vec::new(),
        min_severity: AlertSeverity::Warning,
        cooldown_seconds: 3600,
        notify_on_resolve: true,
    };
    assert_eq!(alerts(""), default);
    assert_eq!(config("labels: [x]").alerts, default);
    let slack = Webhook {
        format: WebhookFormat::Slack,
        headers_keychain: Some("ops-token".to_owned()),
        min_severity: Some(AlertSeverity::Critical),
        events: Some(BTreeSet::from([AlertEventKind::Queue, AlertEventKind::SpawnBackoff])),
        notify_on_resolve: Some(false),
        ..webhook("slack", "https://hooks.slack.com/services/x")
    };
    let full = Alerts {
        enabled: true,
        webhooks: vec![slack, webhook("all", "http://localhost:8080")],
        min_severity: AlertSeverity::Critical,
        cooldown_seconds: 900,
        notify_on_resolve: false,
    };
    let keys = "enabled: true, min_severity: critical, cooldown_seconds: 900, notify_on_resolve: false, webhooks: \
                [{name: slack, url: ' https://hooks.slack.com/services/x ', format: slack, headers_keychain: ops-token, \
                min_severity: critical, events: [spawn-backoff, queue, queue], notify_on_resolve: false}, {name: all, \
                url: 'http://localhost:8080'}]";
    assert_eq!(alerts(keys), full);
}

// Swift: AlertsConfigTests.testLegacySingleWebhookBecomesOneNamedDefault.
#[test]
fn the_old_single_webhook_is_one_called_default() {
    let ntfy = Webhook {
        format: WebhookFormat::Ntfy,
        ..webhook("default", "https://ntfy.sh/kinhin")
    };
    let keys = "enabled: true, webhook: {name: Ignored!, url: 'https://ntfy.sh/kinhin', format: ntfy}";
    assert_eq!(alerts(keys).webhooks, [ntfy]);
    assert_eq!(alerts("webhook: {format: slack}").webhooks, []);
}

// Swift: AlertsConfigTests.testRejections.
#[test]
fn a_bad_section_is_refused() {
    let longest = "a".repeat(128);
    assert_loads(&[&format!(
        "alerts: {{webhooks: [{{name: {longest}, url: 'https://a.example.com'}}]}}"
    )]);
    let longer = format!("alerts: {{webhooks: [{{name: {longest}a, url: 'https://a.example.com'}}]}}");
    let too_long = format!(
        "alerts.webhooks[0].name must be a Keychain account name of letters, digits, '.', '_' or '-' (at most 128 \
         characters), got '{longest}a'"
    );
    assert_refused(&[(&longer, &too_long)]);
    assert_refused(&[
        (
            "alerts: {enabled: true}",
            "alerts.enabled needs at least one entry in alerts.webhooks",
        ),
        (
            "alerts: {min_severity: loud}",
            "alerts.min_severity must be warning or critical, got 'loud'",
        ),
        (
            "alerts: {cooldown_seconds: 59}",
            "alerts.cooldown_seconds must be between 60 and 86400, got 59",
        ),
        (
            "alerts: {bogus: 1}",
            "unknown key 'alerts.bogus'. Unknown keys are rejected so a typo cannot silently fall back to a default; \
             remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "alerts: {webhook: {url: 'http://example.com/x'}}",
            "alerts.webhook.url must be an https URL (http only for localhost, 127.0.0.1 or ::1)",
        ),
        (
            "alerts: {webhook: {url: 'https://a.example.com', format: pager}}",
            "alerts.webhook.format must be generic, slack, discord or ntfy, got 'pager'",
        ),
        (
            "alerts: {webhook: {headers_keychain: bad name!}}",
            "alerts.webhook.headers_keychain must be a Keychain account name of letters, digits, '.', '_' or '-' (at \
             most 128 characters), got 'bad name!'",
        ),
        (
            "alerts: {webhook: {url: 'https://a.example.com'}, webhooks: []}",
            "alerts.webhook and alerts.webhooks are both set; use alerts.webhooks only",
        ),
        (
            "alerts: {webhooks: [{url: 'https://a.example.com'}]}",
            "alerts.webhooks[0].name must be a Keychain account name of letters, digits, '.', '_' or '-' (at most \
             128 characters), got ''",
        ),
        ("alerts: {webhooks: [{name: a}]}", "alerts.webhooks[0].url is required"),
        (
            "alerts: {webhooks: [{name: a, url: 'https://a.example.com', events: [bogus]}]}",
            "alerts.webhooks[0].events has unknown event type 'bogus'; use disk, credentials, queue, spawn-backoff, \
             orphans, startup, image-update",
        ),
        (
            "alerts: {webhooks: [{name: a, url: 'https://a.example.com', events: []}]}",
            "alerts.webhooks[0].events must not be empty; omit it to receive every event type",
        ),
        (
            "alerts: {webhooks: [{name: a, url: 'https://a.example.com', min_severity: loud}]}",
            "alerts.webhooks[0].min_severity must be warning or critical, got 'loud'",
        ),
        (
            "alerts: {webhooks: [{name: a, url: 'https://a.example.com'}, {name: a, url: 'https://b.example.com'}]}",
            "alerts.webhooks[1].name 'a' is used twice",
        ),
    ]);
}

// Swift: `AlertEventKind.of(source:)`.
#[test]
fn a_source_belongs_to_the_kind_in_front_of_its_colon() {
    for (source, kind) in [
        ("disk", Some(AlertEventKind::Disk)),
        ("queue:main", Some(AlertEventKind::Queue)),
        ("spawn-backoff", Some(AlertEventKind::SpawnBackoff)),
        ("healing", None),
        ("", None),
    ] {
        assert_eq!(AlertEventKind::of(source), kind, "{source}");
    }
}
