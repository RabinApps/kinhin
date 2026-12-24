//! What the models are told. `HealingPrompt.swift` and `DecisionPrompt.swift`. The words were tuned on real models there,
//! so they are the same here, except that the fleet need not be on a Mac.

use std::collections::BTreeMap;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Redactor;
use kinhin_fleet::healing::{AdviceRequest, Remediation, RemediationKind};

/// The answer that no repair fits.
pub(super) const NONE: &str = "none";
/// The tokens a model may use for the question and the answer.
pub(super) const CONTEXT_TOKENS: usize = 4_096;
/// The most characters of a question: about four for each token, and half of the tokens for the rest.
const BUDGET: usize = CONTEXT_TOKENS * 4 / 2;

/// What a language model has to do.
pub(super) const INSTRUCTIONS: &str = "You choose a fix for a problem in a self-hosted CI runner fleet on one machine. \
    Pick only from the fixes listed, or none when no listed fix addresses the problem. Use only facts stated in the \
    problem and the log lines; do not guess a cause they do not name.";

/// What a decision model has to do.
pub(super) const QUESTION: &str = "Which fix addresses the cause?";

const HEADER: &str = "Choose the one fix whose cause matches the logs. Use only what the problem and logs state. If no \
    listed fix addresses the cause, choose none. Do not pick a fix just because it is offered. The logs are the \
    evidence: a fix is right only when the logs name its cause.\n\n";

const NONE_WHEN: &str = "Pick none when the runtime fails every lookup, the forge rejects the token (401 or 403), the \
    disk is full from something other than the caches and images listed, or the logs show no real failure.";

/// The problem, the repairs and the newest lines of the log.
pub(super) fn problem(request: &AdviceRequest, redactor: &LogRedactor) -> String {
    fit("", request, redactor)
}

/// The same for a decision model.
pub(super) fn state(request: &AdviceRequest, redactor: &LogRedactor) -> String {
    fit(HEADER, request, redactor)
}

/// When the log is too long, its oldest part goes.
fn fit(header: &str, request: &AdviceRequest, redactor: &LogRedactor) -> String {
    let signal = &request.signal;
    let subject = signal.subject.as_ref().map(|subject| format!(", {subject}"));
    let fixes: Vec<_> = request.candidates.iter().map(Remediation::summary).collect();
    let head = format!(
        "{header}Problem ({}{}): {}\nFixes kinhin may apply: {}.\nRecent log lines:\n",
        signal.kind.as_str(),
        subject.unwrap_or_default(),
        signal.detail,
        fixes.join("; ")
    );
    let room = BUDGET.saturating_sub(head.chars().count());
    // Masked before it is cut: nothing recognises half of a token.
    let context = redactor.redact(&request.context);
    let surplus = context.chars().count().saturating_sub(room);
    let head: String = redactor.redact(&head).chars().take(BUDGET).collect();
    head + &context.chars().skip(surplus).collect::<String>()
}

/// When each answer is the right one.
pub(super) fn criteria(candidates: &[Remediation]) -> BTreeMap<&'static str, String> {
    let criterion = |fix: &Remediation| {
        let name = fix.kind.as_str();
        (name, format!("Pick {name} only when {}.", precondition(fix.kind)))
    };
    let none = (NONE, NONE_WHEN.to_owned());
    candidates.iter().map(criterion).chain([none]).collect()
}

const fn precondition(kind: RemediationKind) -> &'static str {
    match kind {
        RemediationKind::RecycleInstance => {
            "the runtime lists its other VMs normally and this one is missing from the list"
        }
        RemediationKind::RetryForgeAttach => "the forge gave a transient error such as a timeout, a reset or a 5xx",
        RemediationKind::PruneToolchainCache => "the toolchain cache is the large, unused thing filling the disk",
        RemediationKind::PruneTartCache => {
            "Tart's OCI pull cache is bounded by tart_cache and is the large, unused thing filling the disk"
        }
        RemediationKind::PruneImages => "unused images or the image store are what fill the disk or run out of space",
        RemediationKind::RepairTart => "tart itself is killed or fails on launch",
        RemediationKind::RepairRuntime => "the runtime is not installed or cannot start VMs",
        RemediationKind::StartContainerSystem => "the Apple container system is stopped",
        _ => "the logs name the cause this fix addresses",
    }
}

#[cfg(test)]
mod tests {
    use kinhin_fleet::healing::{Signal, SignalKind};

    use super::*;

    const TOKEN: &str = "ghp_abcdefghijklmnopqrstuvwxyz0123456789";

    fn request(context: &str) -> AdviceRequest {
        let account = Some("gitea".to_owned());
        AdviceRequest {
            signal: Signal::new(SignalKind::QueueUnreadable, "HTTP 503 from gitea.local").about("gitea"),
            candidates: vec![Remediation::new(RemediationKind::RetryForgeAttach, account)],
            context: context.to_owned(),
        }
    }

    #[test]
    fn a_question_has_the_problem_the_repairs_and_the_log() {
        let redactor = LogRedactor::new().unwrap();
        let mut request = request("warn engine: 503");
        let expected = "Problem (queue_unreadable, gitea): HTTP 503 from gitea.local\nFixes kinhin may apply: re-attach \
                        account gitea.\nRecent log lines:\nwarn engine: 503";
        assert_eq!(problem(&request, &redactor), expected);
        assert_eq!(state(&request, &redactor), format!("{HEADER}{expected}"));
        request.signal.subject = None;
        assert!(problem(&request, &redactor).starts_with("Problem (queue_unreadable): "));
    }

    #[test]
    fn a_long_log_loses_its_oldest_lines() {
        let redactor = LogRedactor::new().unwrap();
        let context = format!("{}{TOKEN}\nnewest line é", "old line\n".repeat(2_000));
        for text in [problem, state].map(|text| text(&request(&context), &redactor)) {
            assert_eq!(text.chars().count(), BUDGET);
            assert!(text.ends_with("newest line é"));
            assert!(text.contains("HTTP 503 from gitea.local"));
            assert!(!text.contains(TOKEN));
        }
        let mut endless = request("a line");
        endless.signal.detail = "x".repeat(10_000);
        assert_eq!(problem(&endless, &redactor).chars().count(), BUDGET);
    }

    #[test]
    fn each_option_says_when_it_is_right() {
        let all: Vec<_> = RemediationKind::ALL
            .iter()
            .map(|kind| Remediation::new(*kind, None))
            .collect();
        let criteria = criteria(&all);
        assert_eq!(criteria.len(), RemediationKind::ALL.len() + 1);
        for (name, text) in criteria {
            assert!(text.starts_with(&format!("Pick {name} ")), "{text}");
        }
    }
}
