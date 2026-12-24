//! The capabilities of an Azure Pipelines agent, which a job names in its demands. The script that starts an agent and the
//! forge that looks for its jobs have to read a label alike.

use crate::text::trim_spaces;

/// The name that `label` (`name` or `name=value`) has as a capability. An agent reads its capabilities from environment
/// variables, so `kinhin-docker` becomes `kinhin_docker`. `None` when nothing usable is left.
#[must_use]
pub fn capability_name(label: &str) -> Option<String> {
    let name = label.split_once('=').map_or(label, |(name, _)| name);
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || c == '_';
    let name: String = trim_spaces(name)
        .chars()
        .map(|c| if is_allowed(c) { c } else { '_' })
        .collect();
    if name.chars().all(|c| c == '_') {
        return None;
    }
    let starts_with_digit = name.starts_with(|c: char| c.is_ascii_digit());
    Some(if starts_with_digit { format!("_{name}") } else { name })
}

/// The value that `label` asks for; `None` for a plain name, which any value satisfies.
#[must_use]
pub fn capability_value(label: &str) -> Option<&str> {
    label.split_once('=').map(|(_, value)| value)
}

#[cfg(test)]
mod tests {
    use super::*;

    // AzureDevOpsForgeTests.testPoolMarkersBecomeValidCapabilities, the names
    #[test]
    fn a_label_is_a_variable_with_a_value() {
        for (label, name, value) in [
            ("kinhin", Some("kinhin"), None),
            (" xcode =16=1", Some("xcode"), Some("16=1")),
            ("kinhin-docker", Some("kinhin_docker"), None),
            ("9lives=", Some("_9lives"), Some("")),
            ("é x", Some("__x"), None),
            ("---", None, None),
            ("", None, None),
            ("=a", None, Some("a")),
        ] {
            assert_eq!(capability_name(label).as_deref(), name, "{label}");
            assert_eq!(capability_value(label), value, "{label}");
        }
    }
}
