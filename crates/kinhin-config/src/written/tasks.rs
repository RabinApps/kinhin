//! Scheduled tasks.

use std::collections::BTreeMap;

use crate::text::{is_word, trim_spaces};
use crate::yaml::{Decode, DecodeError, Fields, Node, Path};

record! {
    /// One `tasks:` entry.
    struct Task {
        name: String = "name",
        run: String = "run",
        schedule: TaskSchedule = "schedule",
        runtime: String = "runtime",
        image: String = "image",
        isolation: String = "isolation",
        profile: String = "profile",
        timeout: Duration = "timeout",
        retries: i64 = "retries",
        concurrency: String = "concurrency",
        missed: String = "missed",
        env: BTreeMap<String, String> = "env",
        secrets: BTreeMap<String, Secret> = "secrets",
        network: Vec<String> = "network",
        artifacts: Vec<String> = "artifacts",
        allow_read: Vec<String> = "allow_read",
        inspect_tls: bool = "inspect_tls",
        notify: bool = "notify",
    }
}

record! {
    /// `tasks[].schedule:`.
    struct TaskSchedule {
        cron: String = "cron",
        timezone: String = "timezone",
        every: Duration = "every",
    }
}

/// A duration as written: `6h`, `30m`, `90s`, or a bare number of seconds.
#[derive(Debug)]
pub(crate) struct Duration(pub(crate) String);

impl Duration {
    /// The seconds in `90s`, `30m`, `6h`, `1d`, `2w` or `90`: more than none. `None` when it is no such text.
    pub(crate) fn seconds(&self) -> Option<i64> {
        let text = trim_spaces(&self.0).to_lowercase();
        let units = [("s", 1), ("m", 60), ("h", 3600), ("d", 86_400), ("w", 604_800)];
        let with_unit = units
            .iter()
            .find_map(|(unit, seconds)| Some((text.strip_suffix(unit)?, *seconds)));
        let (digits, unit) = with_unit.unwrap_or((&text, 1));
        let is_number = |c: char| c.is_ascii_digit();
        if !is_word(digits, is_number, is_number) || digits.bytes().all(|digit| digit == b'0') {
            return None;
        }
        // Only a number that is too large does not parse now. It stays the longest time there is.
        Some(digits.parse::<i64>().unwrap_or(i64::MAX).saturating_mul(unit))
    }
}

impl Decode for Duration {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        String::decode(node, path).map(Self)
    }
}

/// One `secrets:` entry: the name of a stored secret, or a mapping that says more.
#[derive(Debug)]
pub(crate) struct Secret {
    pub(crate) keychain: String,
    pub(crate) env: bool,
}

impl Decode for Secret {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        if let Ok(keychain) = String::decode(node, path) {
            return Ok(Self { keychain, env: false });
        }
        let fields = Fields::of(node, path)?;
        if let Some(unknown) = fields.names().filter(|name| !["keychain", "env"].contains(name)).min() {
            let problem = format!("unknown key '{unknown}': use keychain and env");
            return Err(DecodeError::other(&Path::Key(path, unknown), &problem));
        }
        Ok(Self {
            keychain: fields.required("keychain")?,
            env: fields.optional("env")?.unwrap_or(false),
        })
    }
}
