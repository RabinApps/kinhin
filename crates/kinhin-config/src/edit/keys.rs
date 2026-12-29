//! The keys that can be edited, and what each one takes.

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use super::value::Value;
use super::{EditError, EntryList, Setting};
use crate::text::trim_spaces;

/// What a key takes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Kind {
    /// `true` or `false`.
    Flag,
    /// A whole number.
    Number,
    /// Text in quotes.
    Text,
    /// Text that is one of a few words.
    Word,
    /// Text without spaces around it, and not empty.
    Address,
    /// A list of texts in quotes.
    Texts,
    /// A list of words.
    Words,
    /// Labels: there has to be one, and none may be blank.
    Labels,
    /// `runtimes.budget`.
    Shares,
    /// All of `toolchains`.
    Toolchains,
    /// A whole section, which can only be removed.
    Section,
}

const TOOLCHAINS: [(&str, Kind); 4] = [
    ("toolchains", Kind::Toolchains),
    ("toolchains.specs", Kind::Texts),
    ("toolchains.brew", Kind::Texts),
    ("toolchains.stacks", Kind::Texts),
];

const SETTINGS: &[(&str, Kind)] = &[
    ("labels", Kind::Labels),
    ("min_runners", Kind::Number),
    ("max_runners", Kind::Number),
    ("warm_pool", Kind::Number),
    ("warm_max_age_minutes", Kind::Number),
    ("runners_per_vm", Kind::Number),
    ("isolation", Kind::Word),
    ("strict_runners_per_vm", Kind::Number),
    ("poll_interval", Kind::Number),
    ("auto_resume", Kind::Flag),
    ("autostart", Kind::Flag),
    ("image", Kind::Text),
    ("base_image", Kind::Text),
    ("image_min_idle", Kind::Number),
    ("vm.cpu", Kind::Number),
    ("vm.memory_gb", Kind::Number),
    ("vm.ephemeral", Kind::Flag),
    ("reserve.cpu", Kind::Number),
    ("reserve.memory_gb", Kind::Number),
    ("reserve.disk_gb", Kind::Number),
    ("container", Kind::Section),
    ("container.enabled", Kind::Flag),
    ("container.image", Kind::Text),
    ("container.base_image", Kind::Text),
    ("container.platform", Kind::Text),
    ("container.cpus", Kind::Number),
    ("container.memory_gb", Kind::Number),
    ("container.min_idle", Kind::Number),
    ("container.labels", Kind::Labels),
    ("container.docker", Kind::Flag),
    ("container.provision_script", Kind::Text),
    ("container.toolchains", Kind::Toolchains),
    ("container.toolchains.specs", Kind::Texts),
    ("container.toolchains.brew", Kind::Texts),
    ("container.toolchains.stacks", Kind::Texts),
    ("docker", Kind::Section),
    ("docker.enabled", Kind::Flag),
    ("docker.image", Kind::Text),
    ("docker.base_image", Kind::Text),
    ("docker.platform", Kind::Text),
    ("docker.cpus", Kind::Number),
    ("docker.memory_gb", Kind::Number),
    ("docker.min_idle", Kind::Number),
    ("docker.max_slots", Kind::Number),
    ("docker.provision_script", Kind::Text),
    ("docker.toolchains", Kind::Toolchains),
    ("docker.toolchains.specs", Kind::Texts),
    ("docker.toolchains.brew", Kind::Texts),
    ("docker.toolchains.stacks", Kind::Texts),
    ("hyperv", Kind::Section),
    ("hyperv.enabled", Kind::Flag),
    ("hyperv.image", Kind::Text),
    ("hyperv.user", Kind::Text),
    ("hyperv.switch", Kind::Text),
    ("hyperv.cpus", Kind::Number),
    ("hyperv.memory_gb", Kind::Number),
    ("hyperv.min_idle", Kind::Number),
    ("hyperv.max_slots", Kind::Number),
    ("runtimes.default", Kind::Word),
    ("runtimes.tart.enabled", Kind::Flag),
    ("runtimes.borrow_idle", Kind::Flag),
    ("runtimes.budget", Kind::Shares),
    ("telemetry.enabled", Kind::Flag),
    ("telemetry.prometheus_listen", Kind::Address),
    ("alerts.enabled", Kind::Flag),
];

const ACCOUNT: &[(&str, Kind)] = &[
    ("forge", Kind::Word),
    ("scope", Kind::Text),
    ("instance", Kind::Text),
    ("labels", Kind::Texts),
    ("allow_insecure_http", Kind::Flag),
    ("scale_set.name", Kind::Text),
    ("scale_set.runner_group", Kind::Text),
    ("isolation", Kind::Word),
];

const IMAGE: &[(&str, Kind)] = &[
    ("base_image", Kind::Text),
    ("labels", Kind::Texts),
    ("warm_pool", Kind::Number),
    ("min_idle", Kind::Number),
    ("update", Kind::Word),
    ("provision_script", Kind::Text),
];

const POOL: &[(&str, Kind)] = &[
    ("enabled", Kind::Flag),
    ("default", Kind::Flag),
    ("image", Kind::Text),
    ("base_image", Kind::Text),
    ("cpus", Kind::Number),
    ("memory_gb", Kind::Number),
    ("labels", Kind::Texts),
    ("fleet_labels", Kind::Flag),
    ("min_idle", Kind::Number),
    ("docker", Kind::Flag),
    ("flags", Kind::Texts),
    ("max", Kind::Number),
    ("platform", Kind::Text),
    ("disk_gb", Kind::Number),
    ("provision_script", Kind::Text),
];

const ROUTE: &[(&str, Kind)] = &[
    ("runtime", Kind::Word),
    ("consent", Kind::Flag),
    ("isolation", Kind::Word),
];

const WEBHOOK: &[(&str, Kind)] = &[
    ("url", Kind::Text),
    ("format", Kind::Word),
    ("headers_keychain", Kind::Text),
    ("min_severity", Kind::Word),
    ("events", Kind::Words),
    ("notify_on_resolve", Kind::Flag),
];

/// What `key` takes: a key of an entry of `list`, or one from the top level. It is an error if it cannot be edited.
pub(super) fn kind(list: Option<EntryList>, key: &str) -> Result<Kind, EditError> {
    let keys = match list {
        None => SETTINGS,
        Some(EntryList::Accounts) => ACCOUNT,
        Some(EntryList::Images) => IMAGE,
        Some(EntryList::ContainerPools) => POOL,
        Some(EntryList::Routes) => ROUTE,
        Some(EntryList::Webhooks) => WEBHOOK,
    };
    let toolchains = match list {
        None | Some(EntryList::Images | EntryList::ContainerPools) => TOOLCHAINS.as_slice(),
        Some(EntryList::Accounts | EntryList::Routes | EntryList::Webhooks) => &[],
    };
    let known = keys.iter().chain(toolchains).find(|(name, _)| *name == key);
    known
        .map(|(_, kind)| *kind)
        .ok_or_else(|| EditError::Unsupported(format!("'{key}' is no setting that can be edited here")))
}

impl Kind {
    /// `setting` as it is written behind `key`. `None` removes the key.
    pub(super) fn value(self, key: &str, setting: &Setting) -> Result<Option<Value>, EditError> {
        let words = |words: &[String]| Value::List(words.iter().cloned().map(Value::Word).collect());
        let value = match (self, setting) {
            (Self::Flag, Setting::Flag(is_on)) => Value::Plain(is_on.to_string()),
            (Self::Number, Setting::Number(number)) => Value::Plain(number.to_string()),
            (Self::Text, Setting::Text(text)) => Value::Text(text.clone()),
            (Self::Word, Setting::Text(text)) => Value::Word(text.clone()),
            (Self::Address, Setting::Text(text)) if !trim_spaces(text).is_empty() => {
                Value::Text(trim_spaces(text).to_owned())
            }
            (Self::Texts, Setting::List(texts)) => Value::texts(texts),
            (Self::Words, Setting::List(texts)) => words(texts),
            (Self::Labels, Setting::List(labels)) => {
                check_labels(key, labels)?;
                Value::texts(labels)
            }
            (Self::Shares, Setting::Shares(shares)) => {
                let is_share = |share: &f64| share.is_finite() && *share >= 0.0;
                if !shares.values().all(is_share) {
                    return Err(EditError::Validation(format!("{key} must have shares of 0 or more")));
                }
                let shares = shares
                    .iter()
                    .map(|(name, share)| (name.clone(), Value::Plain(rounded(*share))));
                let shares: Vec<_> = shares
                    .filter(|(_, share)| *share != Value::Plain("0".to_owned()))
                    .collect();
                return Ok((!shares.is_empty()).then_some(Value::Map(shares)));
            }
            (Self::Toolchains, Setting::Toolchains(tools)) => toolchains(tools),
            _ => return Err(EditError::Validation(format!("{key} must be {}", self.expected()))),
        };
        Ok(Some(value))
    }

    const fn expected(self) -> &'static str {
        match self {
            Self::Flag => "true or false",
            Self::Number => "a whole number",
            Self::Text | Self::Word => "text",
            Self::Address => "a port or host:port, or removed",
            Self::Texts | Self::Words | Self::Labels => "a list",
            Self::Shares => "shares",
            Self::Toolchains => "toolchains",
            Self::Section => "removed or changed key by key",
        }
    }
}

/// `tools` as `toolchains:` has them. What the config does not say is left out.
fn toolchains(tools: &ToolchainsConfig) -> Value {
    let named = |(key, value): (&str, Option<Value>)| value.map(|value| (key.to_owned(), value));
    let release = |(name, release): (&String, &ReleaseSettings)| {
        let text = |text: &Option<String>| text.clone().map(Value::Text);
        let keys = [
            ("repository", text(&release.repository)),
            ("base_url", text(&release.base_url)),
            ("checksum", text(&release.checksum)),
        ];
        (name.clone(), Value::Map(keys.into_iter().filter_map(named).collect()))
    };
    let texts = |texts: &Option<Vec<String>>| texts.as_deref().map(Value::texts);
    let releases = tools.releases.as_ref();
    let keys = [
        ("specs", texts(&tools.specs)),
        ("brew", texts(&tools.brew)),
        ("stacks", texts(&tools.stacks)),
        (
            "releases",
            releases.map(|releases| Value::Map(releases.iter().map(release).collect())),
        ),
    ];
    Value::Map(keys.into_iter().filter_map(named).collect())
}

fn check_labels(key: &str, labels: &[String]) -> Result<(), EditError> {
    let problem = if labels.is_empty() && key == "labels" {
        "labels must not be empty (the fleet's base label set)"
    } else if labels.is_empty() {
        "container.labels must not be empty when present (remove the key instead)"
    } else if labels.iter().any(|label| trim_spaces(label).is_empty()) {
        "labels must not contain blank entries"
    } else {
        return Ok(());
    };
    Err(EditError::Validation(problem.to_owned()))
}

/// `share` without more digits than a person would write.
fn rounded(share: f64) -> String {
    let text = format!("{share:.6}");
    text.trim_end_matches('0').trim_end_matches('.').to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_share_is_written_short() {
        for (share, expected) in [
            (1.0, "1"),
            (0.5, "0.5"),
            (100.0, "100"),
            (2.0 / 3.0, "0.666667"),
            (1e-9, "0"),
        ] {
            assert_eq!(rounded(share), expected);
        }
    }
}
