//! `alerts:`: telling a chat or another service about problems.

use std::collections::BTreeSet;

use crate::error::Result;
use crate::text::trim_spaces;
use crate::url::Url;
use crate::value::{Choice, choose, find, listed, within};
use crate::written;

choice! {
    /// How bad a problem is.
    pub enum AlertSeverity {
        /// Something needs a look.
        Warning = "warning",
        /// Jobs do not run.
        Critical = "critical",
    }
}

choice! {
    /// The body a webhook wants.
    pub enum WebhookFormat {
        /// The event as JSON.
        Generic = "generic",
        /// Slack's.
        Slack = "slack",
        /// Discord's.
        Discord = "discord",
        /// ntfy's.
        Ntfy = "ntfy",
    }
}

choice! {
    /// What an alert can be about.
    pub enum AlertEventKind {
        /// The disk is nearly full.
        Disk = "disk",
        /// A token is missing or refused.
        Credentials = "credentials",
        /// Jobs wait and nothing starts them.
        Queue = "queue",
        /// Instances fail to start.
        SpawnBackoff = "spawn-backoff",
        /// Instances or runners were left behind.
        Orphans = "orphans",
        /// The daemon could not start the fleet.
        Startup = "startup",
        /// An image has a newer base, or could not be prepared again.
        ImageUpdate = "image-update",
    }
}

impl AlertEventKind {
    /// What the alert of `source` is about: `queue:main` is about the queue. `None` for a source that `events` cannot name,
    /// such as `healing`, which only a webhook without `events` gets.
    #[must_use]
    pub fn of(source: &str) -> Option<Self> {
        find(source.split(':').next().unwrap_or(source))
    }
}

/// `alerts:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Alerts {
    /// `alerts.enabled`.
    pub enabled: bool,
    /// `alerts.webhooks`: where alerts go.
    pub webhooks: Vec<Webhook>,
    /// `alerts.min_severity`, for the webhooks that do not say.
    pub min_severity: AlertSeverity,
    /// `alerts.cooldown_seconds`: how long a problem that stays is not told again.
    pub cooldown_seconds: i64,
    /// `alerts.notify_on_resolve`: also tell when it is over, for the webhooks that do not say.
    pub notify_on_resolve: bool,
}

/// One `alerts.webhooks` entry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Webhook {
    /// `name`: its own name among the webhooks.
    pub name: String,
    /// `url`: where to post.
    pub url: String,
    /// `format`.
    pub format: WebhookFormat,
    /// `headers_keychain`: the name its token is stored under, if it wants one.
    pub headers_keychain: Option<String>,
    /// `min_severity`, or `None` for that of `alerts:`.
    pub min_severity: Option<AlertSeverity>,
    /// `events`: what it is told about, or `None` for everything.
    pub events: Option<BTreeSet<AlertEventKind>>,
    /// `notify_on_resolve`, or `None` for that of `alerts:`.
    pub notify_on_resolve: Option<bool>,
}

impl Default for Alerts {
    fn default() -> Self {
        Self {
            enabled: false,
            webhooks: Vec::new(),
            min_severity: AlertSeverity::Warning,
            cooldown_seconds: 3600,
            notify_on_resolve: true,
        }
    }
}

pub(crate) fn read(written: Option<&written::Alerts>) -> Result<Alerts> {
    let default = Alerts::default();
    let Some(written) = written else { return Ok(default) };
    let webhooks = match (&written.webhook, &written.webhooks) {
        (Some(_), Some(_)) => {
            invalid!("alerts.webhook and alerts.webhooks are both set; use alerts.webhooks only")
        }
        (Some(webhook), None) => read_only_webhook(webhook)?,
        (None, webhooks) => read_webhooks(webhooks.as_deref().unwrap_or_default())?,
    };
    let min_severity = severity(written.min_severity.as_deref(), "alerts")?;
    let cooldown = within(written.cooldown_seconds, &(60..=86_400), "alerts.cooldown_seconds", "")?;
    let enabled = written.enabled.unwrap_or(default.enabled);
    if enabled && webhooks.is_empty() {
        invalid!("alerts.enabled needs at least one entry in alerts.webhooks");
    }
    Ok(Alerts {
        enabled,
        webhooks,
        min_severity: min_severity.unwrap_or(default.min_severity),
        cooldown_seconds: cooldown.unwrap_or(default.cooldown_seconds),
        notify_on_resolve: written.notify_on_resolve.unwrap_or(default.notify_on_resolve),
    })
}

/// `alerts.webhook:`, the form from before there could be several. Its other keys may be there without a URL, which
/// makes it no webhook.
fn read_only_webhook(written: &written::Webhook) -> Result<Vec<Webhook>> {
    let url = written.url.as_deref().unwrap_or("https://placeholder.invalid");
    let webhook = read_webhook(written, "default", url, "alerts.webhook")?;
    Ok(written.url.iter().map(|_| webhook.clone()).collect())
}

fn read_webhooks(written: &[written::Webhook]) -> Result<Vec<Webhook>> {
    let mut names = BTreeSet::new();
    let entries = written.iter().enumerate().map(|(index, entry)| {
        let key = format!("alerts.webhooks[{index}]");
        let name = entry.name.as_deref().unwrap_or_default();
        let webhook = read_webhook(entry, name, entry.url.as_deref().unwrap_or_default(), &key)?;
        if !names.insert(webhook.name.clone()) {
            invalid!("{key}.name '{}' is used twice", webhook.name);
        }
        Ok(webhook)
    });
    entries.collect()
}

fn read_webhook(written: &written::Webhook, name: &str, url: &str, key: &str) -> Result<Webhook> {
    let name = keychain_name(name, &format!("{key}.name"))?;
    let url = trim_spaces(url);
    if url.is_empty() {
        invalid!("{key}.url is required");
    }
    if !Url::parse(url).is_some_and(|url| url.is_https() || url.is_http() && url.is_loopback()) {
        invalid!("{key}.url must be an https URL (http only for localhost, 127.0.0.1 or ::1)");
    }
    let format = written.format.as_deref();
    let formats = "generic, slack, discord or ntfy";
    let format = format
        .map(|raw| choose(raw, &format!("{key}.format"), formats))
        .transpose()?;
    let headers_keychain = written.headers_keychain.as_deref();
    let headers_keychain = headers_keychain
        .map(|raw| keychain_name(raw, &format!("{key}.headers_keychain")))
        .transpose()?;
    Ok(Webhook {
        name,
        url: url.to_owned(),
        format: format.unwrap_or(WebhookFormat::Generic),
        headers_keychain,
        min_severity: severity(written.min_severity.as_deref(), key)?,
        events: events(written.events.as_deref(), key)?,
        notify_on_resolve: written.notify_on_resolve,
    })
}

fn severity(raw: Option<&str>, key: &str) -> Result<Option<AlertSeverity>> {
    raw.map(|raw| choose(raw, &format!("{key}.min_severity"), "warning or critical"))
        .transpose()
}

fn events(raw: Option<&[String]>, key: &str) -> Result<Option<BTreeSet<AlertEventKind>>> {
    let Some(raw) = raw else { return Ok(None) };
    let mut kinds = BTreeSet::new();
    for name in raw {
        let Some(kind) = find::<AlertEventKind>(name) else {
            let known = listed(AlertEventKind::CASES.iter().map(|(_, name)| *name));
            invalid!("{key}.events has unknown event type '{name}'; use {known}");
        };
        kinds.insert(kind);
    }
    if kinds.is_empty() {
        invalid!("{key}.events must not be empty; omit it to receive every event type");
    }
    Ok(Some(kinds))
}

/// The name that a token can be stored under for `headers_keychain`, or `None` when `raw` is none.
#[must_use]
pub fn token_name(raw: &str) -> Option<String> {
    keychain_name(raw, "").ok()
}

/// A name that a secret can be stored under.
pub(crate) fn keychain_name(raw: &str, key: &str) -> Result<String> {
    let name = trim_spaces(raw);
    if name.chars().count() > 128 || !crate::text::is_tame(name) {
        invalid!(
            "{key} must be a Keychain account name of letters, digits, '.', '_' or '-' (at most 128 characters), got \
             '{raw}'"
        );
    }
    Ok(name.to_owned())
}
