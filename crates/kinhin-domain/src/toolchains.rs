//! The toolchains a project asks for.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

/// Declarative toolchain installs for one project. Every entry installs exactly its own pieces, nothing is added
/// implicitly. The catalog is advisory: unknown `specs` pass through to mise and unknown `brew` formulas to brew (config
/// entries only; a repo's `.kinhin.yml` is catalog-only).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ToolchainsConfig {
    /// mise specs, such as `go@1.23.4`, `node@22` or `java@temurin-17`.
    pub specs: Option<Vec<String>>,
    /// Homebrew formulas and casks, such as `wget`.
    pub brew: Option<Vec<String>>,
    /// Curated multi-tool recipes from the catalog, such as `flutter`, `flutter@3.24.0` or `expo`.
    pub stacks: Option<Vec<String>>,
    /// Download settings for the release-installed tools in `specs`, keyed by tool id.
    pub releases: Option<BTreeMap<String, ReleaseSettings>>,
}

/// How one release-installed tool is downloaded; its version is the one its spec names.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReleaseSettings {
    /// `sha256:` plus 64 hex characters of the asset the bake downloads.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub checksum: Option<String>,
    /// A repository other than the catalog's (`owner/name` on GitHub).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<String>,
    /// A mirror's release prefix, through `/releases`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_url: Option<String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn release_settings_use_the_config_keys_and_leave_out_what_is_unset() {
        let settings = ReleaseSettings {
            base_url: Some("https://m/releases".to_owned()),
            ..Default::default()
        };
        let json = serde_json::to_string(&settings).unwrap();
        assert_eq!(json, r#"{"base_url":"https://m/releases"}"#);
        assert_eq!(serde_json::from_str::<ReleaseSettings>(&json).unwrap(), settings);
    }
}
