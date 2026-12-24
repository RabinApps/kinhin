//! Which jobs an agent can take. A job has agent query rules (`queue=ios`, `os=macos*`), and an agent has tags.

use std::collections::BTreeMap;

use kinhin_domain::{RUNTIME_TAG, split_agent_tag};

const QUEUE: &str = "queue";

/// The queue that agents with `tags` join: that of their last `queue` tag, else the `default` one of the cluster.
pub(super) fn queue_of<'a>(tags: &'a [String], default: &'a str) -> &'a str {
    let mut tags = tags.iter().rev().filter_map(|tag| split_agent_tag(tag));
    tags.find(|(key, _)| *key == QUEUE).map_or(default, |(_, queue)| queue)
}

/// Whether agents with `tags` can take a job with `rules`: each rule has a tag with its key and a value that fits. A job
/// without a queue is for the `default` one.
///
/// A rule about what the agent runs on is for the pool to satisfy, not for the account.
pub(super) fn satisfies(tags: &[String], rules: &[String], default: &str) -> bool {
    let mut values: BTreeMap<_, _> = tags.iter().filter_map(|tag| split_agent_tag(tag)).collect();
    let queue = queue_of(tags, default);
    values.insert(QUEUE, queue);
    let rules = || {
        let rules = rules.iter().filter_map(|rule| split_agent_tag(rule));
        rules.filter(|(key, _)| *key != RUNTIME_TAG)
    };
    let has_queue = rules().any(|(key, _)| key == QUEUE);
    (has_queue || queue == default) && rules().all(|(key, pattern)| values.get(key).is_some_and(|it| fits(it, pattern)))
}

/// The rules as the labels that jobs are routed by: `kinhin-runtime=docker` is the label `kinhin-docker`.
pub(super) fn routing_labels(rules: Vec<String>) -> Vec<String> {
    let label = |rule: String| match split_agent_tag(&rule) {
        Some((RUNTIME_TAG, runtime)) if !runtime.is_empty() => format!("kinhin-{runtime}"),
        _ => rule,
    };
    rules.into_iter().map(label).collect()
}

/// Whether `value` is what `pattern` says, in which `*` is any text.
fn fits(value: &str, pattern: &str) -> bool {
    let Some((start, rest)) = pattern.split_once('*') else {
        return value == pattern;
    };
    let (middle, end) = rest.rsplit_once('*').unwrap_or(("", rest));
    let Some(mut value) = value.strip_prefix(start).and_then(|value| value.strip_suffix(end)) else {
        return false;
    };
    middle.split('*').all(|part| {
        let found = value.split_once(part);
        value = found.map_or("", |(_, after)| after);
        found.is_some()
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn owned(texts: &[&str]) -> Vec<String> {
        texts.iter().map(|text| (*text).to_owned()).collect()
    }

    // BuildkiteForgeTests.testTagsSatisfyEveryRule and testJobWithoutAQueueTargetsTheDefaultQueue
    #[test]
    fn a_job_needs_a_tag_for_every_rule() {
        let tags = ["queue=kinhin", "os=macos", "xcode=16.2"];
        for (tags, rules, default, is_satisfied) in [
            (&tags[..], &["queue=kinhin"][..], "default", true),
            (&tags, &["queue=kinhin", "os=macos"], "default", true),
            (&tags, &["queue=kin*", "xcode=16.*"], "default", true),
            (&tags, &["queue=kinhin", "os=linux"], "default", false),
            (&tags, &["queue=kinhin", "gpu=true"], "default", false),
            (&tags, &["queue=kinhin", "kinhin-runtime=docker"], "default", true),
            (&["queue=kinhin"], &[], "default", false),
            (&["queue=default"], &[], "default", true),
            (&["queue=default", "os=macos"], &["os=macos"], "default", true),
            // testAJobWithNoQueueGoesToTheClustersDefaultQueueWhateverItsName
            (&[], &[], "mac", true),
            (&["queue=mac"], &[], "mac", true),
            (&["queue=kinhin"], &[], "mac", false),
            // The last tag counts, and what is no rule does not.
            (&["queue=a", "queue=b", "plain"], &["queue=b", "plain"], "default", true),
        ] {
            assert_eq!(
                satisfies(&owned(tags), &owned(rules), default),
                is_satisfied,
                "{tags:?} {rules:?} {default}"
            );
        }
    }

    // BuildkiteForgeTests.testQueueDefaultsToTheClustersDefaultQueue
    #[test]
    fn agents_without_a_queue_join_the_default_one() {
        assert_eq!(queue_of(&owned(&["os=macos"]), "mac"), "mac");
        assert_eq!(queue_of(&owned(&["queue=kinhin", "os=macos"]), "mac"), "kinhin");
    }

    // BuildkiteForgeTests.testGlobMatching
    #[test]
    fn a_star_is_any_text() {
        for (value, pattern, is_fit) in [
            ("macos-15", "macos-15", true),
            ("macos-15", "macos-*", true),
            ("macos-15", "*-15", true),
            ("macos-15-arm", "mac*15*", true),
            ("anything", "*", true),
            ("anything", "**", true),
            ("linux-15", "macos-*", false),
            ("macos-14", "*-15", false),
            ("a-b-c", "a*c*b*", false),
            // The same letter cannot be the start and the end.
            ("ab", "ab*b", false),
        ] {
            assert_eq!(fits(value, pattern), is_fit, "{value} {pattern}");
        }
    }

    // BuildkiteForgeTests.testRuntimeRulesRouteAsMarkersAndAreNotTheAccountsToSatisfy
    #[test]
    fn the_runtime_a_job_asks_for_is_a_label() {
        let rules = owned(&["queue=kinhin", "kinhin-runtime=docker", "kinhin-runtime=", "odd"]);
        let labels = ["queue=kinhin", "kinhin-docker", "kinhin-runtime=", "odd"];
        assert_eq!(routing_labels(rules), labels);
    }
}
