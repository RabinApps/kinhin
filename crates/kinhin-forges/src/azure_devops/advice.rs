//! What is said about a pool in which no job would ever wait.

use std::collections::BTreeSet;
use std::sync::{Mutex, PoisonError};

use kinhin_domain::{capability_name, capability_value};

use super::models::Agent;

/// The pools a warning was given for. One lives as long as the process, so that an account that connects again does not
/// repeat it.
#[derive(Debug, Default)]
pub struct PoolAdvice(Mutex<BTreeSet<String>>);

impl PoolAdvice {
    /// Whether nobody was told about `pool` yet. From then on somebody was.
    pub(super) fn is_first(&self, pool: String) -> bool {
        self.0.lock().unwrap_or_else(PoisonError::into_inner).insert(pool)
    }
}

/// Azure lets a job wait only while some agent of the pool could run it, connected or not. Otherwise it fails the run at
/// once, so a fleet that has no runner while there is no job never sees one. `None` when an agent has every label.
pub(super) fn on_pool(pool: &str, agents: &[Agent], labels: &[String]) -> Option<String> {
    let needs: Vec<_> = labels
        .iter()
        .filter_map(|label| capability_name(label).map(|name| (name, capability_value(label))))
        .collect();
    let has_all = |agent: &Agent| needs.iter().all(|(name, value)| agent.has_capability(name, *value));
    if agents.iter().any(|agent| agent.is_enabled() && has_all(agent)) {
        return None;
    }
    let why = if agents.is_empty() {
        "has no agents"
    } else {
        "has no agent carrying the account's labels as capabilities"
    };
    Some(format!(
        "pool '{pool}' {why}, so Azure will reject labelled jobs instead of queueing them and kinhin can never scale up \
         from zero. Register one permanently offline placeholder agent carrying the account's labels as capabilities; see \
         docs/forges/azuredevops.md (Empty pools)."
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    // AzureDevOpsForgeTests.testEmptyPoolAdvicePointsAtThePlaceholderAgent
    #[test]
    fn a_pool_needs_an_agent_with_every_label() {
        for (agents, labels, why) in [
            ("[]", &["kinhin"][..], Some("has no agents")),
            (r#"[{"id":1,"name":"a"}]"#, &[], None),
            (r#"[{"id":1,"name":"a"}]"#, &["kinhin"], Some("has no agent carrying")),
            (
                r#"[{"id":1,"name":"a"},{"id":2,"name":"b","userCapabilities":{"KINHIN":"true"}}]"#,
                &["kinhin"],
                None,
            ),
            // A disabled one is never given a job.
            (
                r#"[{"id":1,"name":"a","enabled":false,"userCapabilities":{"kinhin":"true"}}]"#,
                &["kinhin"],
                Some("has no agent carrying"),
            ),
            (
                r#"[{"id":1,"name":"a","systemCapabilities":{"xcode":"15"}}]"#,
                &["xcode=16"],
                Some("has no agent carrying"),
            ),
            (
                r#"[{"id":1,"name":"a","userCapabilities":{"x":"1"},"systemCapabilities":{"XCODE":"16"}}]"#,
                &["xcode=16"],
                None,
            ),
        ] {
            let agents: Vec<Agent> = serde_json::from_str(agents).unwrap();
            let labels: Vec<_> = labels.iter().map(|label| (*label).to_owned()).collect();
            let advice = on_pool("Mac Fleet", &agents, &labels);
            assert_eq!(advice.is_some(), why.is_some(), "{advice:?}");
            let start = why.map(|why| format!("pool 'Mac Fleet' {why}")).unwrap_or_default();
            assert!(advice.unwrap_or_default().starts_with(&start));
        }
    }
}
