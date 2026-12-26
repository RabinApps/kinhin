//! Whose token it is.

use kinhin_domain::{AccountName, ForgeId};
use unicode_segmentation::UnicodeSegmentation;

/// Names one stored token.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Account {
    key: String,
    variable: String,
    /// Whether builds from before kinhin had its name may have stored it.
    is_forge: bool,
}

impl Account {
    /// The token of the forge account `name`. The forge's primary account keeps the key from before there were several.
    #[must_use]
    pub fn forge(forge: ForgeId, name: &AccountName) -> Self {
        let primary = format!("{}-pat", forge.as_str());
        let key = if name.as_str() == forge.as_str() {
            primary
        } else {
            format!("{primary}:{name}")
        };
        Self {
            key,
            variable: variable_name(name.as_str()),
            is_forge: true,
        }
    }

    /// The token of an alert endpoint (`alerts.webhook.headers_keychain: NAME`).
    #[must_use]
    pub fn alerts(name: &str) -> Self {
        Self::of_kind("alerts", name)
    }

    /// The token of a telemetry collector (`telemetry.headers_keychain: NAME`).
    #[must_use]
    pub fn telemetry(name: &str) -> Self {
        Self::of_kind("telemetry", name)
    }

    /// The secret of a task (`secrets: {API_KEY: ITEM}`).
    #[must_use]
    pub fn task(item: &str) -> Self {
        Self::of_kind("task", item)
    }

    /// The password of the Windows in the Hyper-V VMs (`hyperv.user`).
    #[must_use]
    pub fn hyperv() -> Self {
        Self::of_kind("hyperv", "guest")
    }

    fn of_kind(kind: &str, name: &str) -> Self {
        Self {
            key: format!("{kind}:{name}"),
            variable: variable_name(&format!("{kind}-{name}")),
            is_forge: false,
        }
    }

    /// What the store calls it, such as `github-pat` or `alerts:ops`. The Swift engine uses the same.
    #[must_use]
    pub fn key(&self) -> &str {
        &self.key
    }

    /// The environment variable that can hold its token, such as `KINHIN_TOKEN_CI_BOT` for the account `ci-bot`.
    #[must_use]
    pub fn variable(&self) -> &str {
        &self.variable
    }

    #[cfg(unix)]
    pub(super) const fn is_forge(&self) -> bool {
        self.is_forge
    }
}

/// In capitals, with `_` for each character, as a person counts them, that is not an ASCII letter or digit.
fn variable_name(name: &str) -> String {
    let capitals = name.to_uppercase();
    let tame = capitals.graphemes(true).map(|character| {
        if character.bytes().all(|byte| byte.is_ascii_alphanumeric()) {
            character
        } else {
            "_"
        }
    });
    format!("KINHIN_TOKEN_{}", tame.collect::<String>())
}

#[cfg(test)]
mod tests {
    use super::*;

    // TokenStoreEnvTests.testVariableNamesFollowTheAccountName
    #[test]
    fn variable_names_follow_the_account_name() {
        for (name, variable) in [
            ("github", "KINHIN_TOKEN_GITHUB"),
            ("gitea", "KINHIN_TOKEN_GITEA"),
            ("work", "KINHIN_TOKEN_WORK"),
            ("ci-bot", "KINHIN_TOKEN_CI_BOT"),
            ("a.b c", "KINHIN_TOKEN_A_B_C"),
            ("MixedCase9", "KINHIN_TOKEN_MIXEDCASE9"),
            ("e\u{301}t\u{e9}", "KINHIN_TOKEN__T_"),
        ] {
            assert_eq!(variable_name(name), variable, "{name}");
        }
    }
}
