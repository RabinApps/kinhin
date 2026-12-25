//! What gives access to something in a config, and how a client gets the config without it.

use kinhin_config::{Config, Document, Secrets, Shown};
use kinhin_core::redact::MASK;
use kinhin_domain::Redactor;

use super::Workshop;

/// The config as a client gets it.
pub(crate) enum View {
    /// Each value and comment was masked by itself.
    ByParts(Shown),
    /// Only the text could be, because it is not YAML, or a secret goes on from one value to the next.
    AsText(String),
}

impl View {
    pub(crate) fn text(&self) -> &str {
        match self {
            Self::ByParts(shown) => shown.text(),
            Self::AsText(text) => text,
        }
    }

    pub(super) const fn parts(&self) -> Option<&Shown> {
        match self {
            Self::ByParts(shown) => Some(shown),
            Self::AsText(_) => None,
        }
    }
}

/// What is a secret in one config.
struct InConfig<'a> {
    workshop: &'a Workshop,
    config: Option<&'a Config>,
}

impl Secrets for InConfig<'_> {
    fn announces(&self, before: &str) -> bool {
        // Any text shows it, so take one that is no secret by itself.
        let redact = |text: &str| self.workshop.redactor.redact(text);
        redact(&format!("{before}x")) != redact(before) + "x"
    }

    fn cut(&self, text: &str, before: &str, is_address: bool) -> String {
        let cut = without_addresses(text, self.config, is_address);
        // Some secrets are only known by what is in front of them: `authorization: token …`.
        let redactor = &self.workshop.redactor;
        let whole = redactor.redact(&format!("{before}{cut}"));
        // When the key changed with it, a secret starts in the key and goes on in the value.
        whole.strip_prefix(&redactor.redact(before)).unwrap_or(MASK).to_owned()
    }
}

impl Workshop {
    /// `text`, which is the config file or would be, without its secrets. `config` is what it loads as.
    pub(crate) fn view(&self, text: &str, config: Option<&Config>) -> View {
        let shown = Document::read(text).ok().map(|document| {
            // An address that is not in the text as it is used says that somebody has to look at how it is written.
            // Until then nobody knows which addresses are secrets.
            let is_there = |url: &String| document.scalars().any(|scalar| scalar.contains(url));
            let mut webhooks = config.iter().flat_map(|config| &config.alerts.webhooks);
            let is_known = webhooks.all(|webhook| is_there(&webhook.url));
            document.shown(&InConfig {
                workshop: self,
                config: config.filter(|_| is_known),
            })
        });
        match shown.filter(|shown| !self.redactor.finds_known(shown.text())) {
            Some(shown) => View::ByParts(shown),
            None => View::AsText(self.without_secrets(text, config)),
        }
    }

    /// `text`, which says something about the config, without what gives access to something.
    pub(crate) fn without_secrets(&self, text: &str, config: Option<&Config>) -> String {
        self.redactor.redact(&without_addresses(text, config, false))
    }
}

/// `text` without the addresses that are secrets. Tokens are never in a config, but the address of a webhook can be a
/// secret, so only its host is left, as in Swift's doctor. While `config` does not load nobody knows which addresses are
/// webhooks, and all of them are cut.
fn without_addresses(text: &str, config: Option<&Config>, is_address: bool) -> String {
    let webhooks = config.iter().flat_map(|config| &config.alerts.webhooks);
    let shown = webhooks.fold(text.to_owned(), |shown, webhook| {
        shown.replace(&webhook.url, &cut_addresses(&webhook.url, |_| true))
    });
    cut_addresses(&shown, |before| {
        is_address || config.is_none() || is_after_url_key(before)
    })
}

/// Leaves only the scheme and the host of the addresses that `applies` to, by the text in front of them.
fn cut_addresses(text: &str, applies: impl Fn(&str) -> bool) -> String {
    let mut shown = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(start) = rest.find("://") {
        let (before, after) = rest.split_at(start + "://".len());
        shown.push_str(before);
        // A comma or a bracket can be a part of it, so what follows one is cut with it.
        let ends = |letter: char| letter.is_whitespace() || matches!(letter, '"' | '\'');
        let (address, next) = after.split_at(after.find(ends).unwrap_or(after.len()));
        rest = next;
        let (host, path) = address.split_at(address.find(['/', '?', '#']).unwrap_or(address.len()));
        let (user, host) = host.rsplit_once('@').map_or((false, host), |(_, host)| (true, host));
        // What follows a mask is no part of the address any more.
        let is_cut = path.trim_start_matches('/').starts_with(MASK);
        if !is_cut && (user || path.len() > 1) && applies(&shown) {
            shown.push_str(host);
            shown.push('/');
            shown.push_str(MASK);
        } else {
            shown.push_str(address);
        }
    }
    shown + rest
}

/// Whether `before`, which ends with the scheme of an address, has the key `url` in front of it.
fn is_after_url_key(before: &str) -> bool {
    let blank = |letter: char| letter.is_whitespace() || matches!(letter, '"' | '\'');
    let key = before
        .trim_end_matches("://")
        .trim_end_matches(char::is_alphanumeric)
        .trim_end_matches(blank);
    let key = key
        .strip_suffix(':')
        .map(|key| key.trim_end_matches(blank).to_lowercase());
    key.is_some_and(|key| key.ends_with("url"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_host_of_an_address_is_left() {
        for (text, expected) in [
            ("url: https://h/a/b", "url: https://h/[REDACTED]"),
            ("url: 'https://h?k=1', x: 1", "url: 'https://h/[REDACTED]', x: 1"),
            (
                "a https://h:1/ b http://u:p@h c",
                "a https://h:1/ b http://h/[REDACTED] c",
            ),
            ("https://h", "https://h"),
            ("{url: https://h/[REDACTED]}", "{url: https://h/[REDACTED]}"),
            ("no address", "no address"),
        ] {
            assert_eq!(cut_addresses(text, |_| true), expected);
            assert_eq!(cut_addresses(text, |_| false), text);
        }
    }

    #[test]
    fn the_key_in_front_says_what_an_address_is() {
        for before in [
            "url: https://",
            "# URL : \"http://",
            "{\"url\": 'https://",
            "url:\n    https://",
        ] {
            assert!(is_after_url_key(before), "{before}");
        }
        for before in ["instance: https://", "see https://", "https://"] {
            assert!(!is_after_url_key(before), "{before}");
        }
    }
}
