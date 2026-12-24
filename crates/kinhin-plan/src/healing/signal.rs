//! The problems. `HealingSignal.swift`, and the token rule of `FleetEngine+Healing.swift`.

use serde::{Deserialize, Serialize};

use super::raw::raw_enum;

raw_enum! {
    /// What is wrong.
    pub enum SignalKind {
        /// An instance that nothing drives was stopped or deleted by someone else. Subject: the instance.
        InstanceGone = "instance_gone",
        /// An instance cannot be removed. Subject: the instance.
        TeardownStuck = "teardown_stuck",
        /// No instance is started because the disk is almost full.
        DiskPressure = "disk_pressure",
        /// The runners of a runtime keep failing to start. Subject: the runtime.
        SpawnFailures = "spawn_failures",
        /// An account could not be attached. Subject: the account.
        AccountDetached = "account_detached",
        /// A token is missing or cannot be read.
        Credentials = "credentials",
        /// The queue of an account could not be read. Subject: the account.
        QueueUnreadable = "queue_unreadable",
        /// The engine's passes keep failing.
        ReconcileFailing = "reconcile_failing",
        /// A check of the setup fails. Subject: the check.
        SetupCheck = "setup_check",
        /// The registry has a newer version of an image. Subject: the image.
        ImageStale = "image_stale",
        /// The machine's CPU or memory has been under pressure for a while. Subject: `cpu` or `memory`.
        HostPressure = "host_pressure",
        /// The fleet has had nothing to do for `healing.idle_grace`, and has instances to spare.
        FleetIdle = "fleet_idle",
    }
}

raw_enum! {
    /// What the engine found out when it looked closer.
    pub enum Evidence {
        /// The instance no longer runs.
        InstanceStopped = "instance_stopped",
        /// The runtime is not installed.
        RuntimeMissing = "runtime_missing",
        /// The runtime does not work.
        RuntimeBroken = "runtime_broken",
        /// Apple's container system is not started.
        ContainerSystemStopped = "container_system_stopped",
        /// macOS kills Tart when it starts.
        TartKilledOnLaunch = "tart_killed_on_launch",
        /// Tart does not work.
        TartBroken = "tart_broken",
        /// The forge refused the token.
        AuthRejected = "auth_rejected",
    }
}

/// One problem. Every pass that sees it makes the same [`key`](Self::key).
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Signal {
    /// What is wrong.
    pub kind: SignalKind,
    /// With what.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
    /// The problem in words, without credentials.
    pub detail: String,
    /// What a closer look showed.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub evidence: Option<Evidence>,
    /// The stable name of the fix a setup check suggests.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub setup_action: Option<String>,
}

impl Signal {
    /// A problem of the whole fleet.
    #[must_use]
    pub fn new(kind: SignalKind, detail: impl Into<String>) -> Self {
        Self {
            kind,
            subject: None,
            detail: detail.into(),
            evidence: None,
            setup_action: None,
        }
    }

    /// The same problem, with `subject`.
    #[must_use]
    pub fn about(mut self, subject: impl Into<String>) -> Self {
        self.subject = Some(subject.into());
        self
    }

    /// What budgets, open events and dismissals are kept by.
    #[must_use]
    pub fn key(&self) -> String {
        key(self.kind.as_str(), self.subject.as_deref())
    }
}

/// `kind`, or `kind:subject`.
pub(super) fn key(kind: &str, subject: Option<&str>) -> String {
    subject.map_or_else(|| kind.to_owned(), |subject| format!("{kind}:{subject}"))
}

/// Whether the message of an account's alert says that the forge refused the token. A rate limit is a 403 too, and a new
/// token does not lift it.
#[must_use]
pub fn is_auth_failure(message: &str) -> bool {
    let text = message.to_lowercase();
    let has_word = ["unauthorized", "forbidden", "bad credentials", "authentication"]
        .iter()
        .any(|word| text.contains(word));
    // As whole numbers: a port or an id may contain the digits.
    let has_code = || {
        text.split(|character: char| !character.is_ascii_digit())
            .any(|number| matches!(number, "401" | "403"))
    };
    !text.contains("rate limit") && (has_word || has_code())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_problem_keeps_its_key() {
        assert_eq!(Signal::new(SignalKind::DiskPressure, "full").key(), "disk_pressure");
        let gone = Signal::new(SignalKind::InstanceGone, "gone").about("kinhin-1-a");
        assert_eq!(gone.key(), "instance_gone:kinhin-1-a");
    }

    #[test]
    fn a_refused_token_is_told_from_other_failures() {
        for text in [
            "HTTP 401: nope",
            "Bad credentials",
            "403 Forbidden",
            "status 403",
            "Authentication failed",
        ] {
            assert!(is_auth_failure(text), "{text}");
        }
        for text in [
            "timed out",
            "port 4013 refused",
            "403: API rate limit exceeded",
            "HTTP 500",
            "",
        ] {
            assert!(!is_auth_failure(text), "{text}");
        }
    }
}
