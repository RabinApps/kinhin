//! The tags of a Buildkite agent, which jobs name in their agent query rules. The script that starts an agent and the
//! forge that looks for its jobs have to read them alike.

/// The key of the tag that says what an agent runs on. A job asks for Docker with `kinhin-runtime=docker`.
pub const RUNTIME_TAG: &str = "kinhin-runtime";

/// The key and the value of `key=value`; `None` for anything else, such as a label of GitHub's kind.
#[must_use]
pub fn split_agent_tag(tag: &str) -> Option<(&str, &str)> {
    let (key, value) = tag.split_once('=')?;
    let key = key.trim();
    (!key.is_empty()).then(|| (key, value.trim()))
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteForge.split
    #[test]
    fn a_tag_has_a_key_and_a_value() {
        for (tag, parts) in [
            ("queue=kinhin", Some(("queue", "kinhin"))),
            (" os = macos 15 ", Some(("os", "macos 15"))),
            ("a=b=c", Some(("a", "b=c"))),
            ("empty=", Some(("empty", ""))),
            ("=value", None),
            ("self-hosted", None),
        ] {
            assert_eq!(split_agent_tag(tag), parts, "{tag}");
        }
    }
}
