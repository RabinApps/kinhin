//! Why a run ended as it did, in the form that Swift's coders give it: `{"failed":{"_0":{"couldNotStart":{…}}}}`.
//! `TaskRunReason.swift`, `TaskError.swift`, `TaskSandboxProblem.swift` and `TaskRuntimeProblem.swift`.
//!
//! The Swift engine sets a history file aside when it finds a case that it does not know. So nothing may be written here
//! that Swift does not have. What only Swift writes stays as it is, in a case `Unknown` at the end.

use kinhin_core::host;
use kinhin_domain::{Iso8601Date, Redactor};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::describe_seconds;
use crate::sandbox::{ALLOW_OWN_USER, SandboxLimit, install_command};

/// Why a run ended, was left out or did not take place.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum RunReason {
    /// Its command returned an error.
    Exited {
        /// The exit code.
        code: i32,
    },
    /// It took longer than it may.
    TimedOut {
        /// How many seconds it may take.
        timeout: Seconds,
    },
    /// Someone stopped it, or the daemon ended.
    Cancelled {},
    /// The process that ran it ended without a word.
    Interrupted {},
    /// It did not start.
    Skipped {
        /// Why not.
        #[serde(rename = "_0")]
        why: SkipReason,
    },
    /// kinhin did not run when it was due.
    Missed {
        /// How often it was due.
        count: i64,
        /// The first time.
        since: Iso8601Date,
    },
    /// Something else went wrong.
    Failed {
        /// What.
        #[serde(rename = "_0")]
        failure: Failure,
    },
    /// The text of an older version.
    Legacy {
        /// The text.
        #[serde(rename = "_0")]
        text: String,
    },
    /// What only the Swift engine knows.
    #[serde(untagged)]
    Unknown(Value),
}

/// Whole seconds. Swift has a floating point number here.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(from = "f64", into = "i64")]
pub struct Seconds(pub i64);

impl From<Seconds> for i64 {
    fn from(seconds: Seconds) -> Self {
        seconds.0
    }
}

impl From<f64> for Seconds {
    fn from(seconds: f64) -> Self {
        let whole = std::time::Duration::try_from_secs_f64(seconds)
            .unwrap_or_default()
            .as_secs();
        Self(i64::try_from(whole).unwrap_or(i64::MAX))
    }
}

/// Why a run did not start.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum SkipReason {
    /// An earlier one was still going.
    AlreadyRunning,
    /// Too many were waiting.
    QueueFull,
}

/// What went wrong with a run other than its command.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum Failure {
    /// It asks for something it cannot get.
    TaskError {
        /// What.
        #[serde(rename = "_0")]
        error: TaskProblem,
    },
    /// Nobody could tell whether an earlier run goes on.
    CouldNotLock {
        /// Why.
        detail: String,
    },
    /// It did not start.
    CouldNotStart {
        /// Why.
        detail: String,
    },
    /// It started, and then nobody could tell how it went on.
    LostTask {
        /// Why.
        detail: String,
    },
    /// It did not start, and nobody knows why.
    DidNotStart {},
    /// What only the Swift engine knows.
    #[serde(untagged)]
    Unknown(Value),
}

/// What a task asks for and cannot get.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum TaskProblem {
    /// Its runtime cannot give the isolation it asks for.
    IsolationUnavailable {
        /// `isolation` of the task.
        #[serde(rename = "_0")]
        isolation: String,
        /// Whether this is a Mac.
        #[serde(rename = "isMacOSHost")]
        is_mac_os_host: bool,
    },
    /// Some of its secrets are not stored.
    SecretsMissing {
        /// Which.
        #[serde(rename = "_0")]
        secrets: Vec<MissingSecret>,
    },
    /// The sandbox cannot run it.
    Sandbox {
        /// Why.
        #[serde(rename = "_0")]
        problem: SandboxProblem,
    },
    /// Its container cannot run it.
    Runtime {
        /// Why.
        #[serde(rename = "_0")]
        problem: RuntimeProblem,
    },
    /// What only the Swift engine knows.
    #[serde(untagged)]
    Unknown(Value),
}

/// A secret that could not be read.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct MissingSecret {
    /// The name the task knows it by.
    pub env: String,
    /// The name it is stored under.
    pub item: String,
    /// Why it could not be read. Without it there is none.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
}

/// Why the sandbox cannot run a task.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum SandboxProblem {
    /// A program that the sandbox needs is missing or of the wrong version, or the sandbox does not hold.
    Requirement {
        /// Everything that is wrong.
        detail: String,
    },
    /// The sandbox does not have what the task needs.
    LimitUnavailable {
        /// What.
        #[serde(rename = "_0")]
        limit: SandboxLimit,
    },
    /// A path for its rules is not absolute.
    RelativePath {
        /// The path.
        #[serde(rename = "_0")]
        path: String,
    },
    /// The run as a separate user did not come about.
    SeparateUser {
        /// Why.
        detail: String,
    },
    /// This Mac has no separate users for tasks.
    #[serde(rename_all = "camelCase")]
    UsersNotInstalled {
        /// What installs them.
        install_command: String,
    },
    /// They are there for someone else.
    UsersWrongOwner {
        /// For whom.
        owner: String,
    },
    /// They are of another version, or someone changed their files.
    UsersNeedReinstall {
        /// What installs them again.
        install_command: String,
    },
    /// One of them has the number of the user themselves.
    #[serde(rename = "usersUseYourID")]
    UsersUseYourId {},
    /// Only a Mac has the separate users it needs.
    UsersNeedMac {},
    /// What an earlier run left could not be removed.
    CouldNotClean {
        /// Of which user.
        user: String,
        /// Why not.
        detail: String,
    },
    /// The administrator of this Mac has not allowed runs as the user themselves.
    OwnUserOff {},
    /// What only the Swift engine knows.
    #[serde(untagged)]
    Unknown(Value),
}

/// Why a container cannot run a task.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum RuntimeProblem {
    /// It cannot hold the task to a list of hosts.
    NetworkUnsupported {
        /// The runtime of the task.
        #[serde(skip_serializing_if = "Option::is_none")]
        runtime: Option<String>,
    },
    /// The config that says what the container is like cannot be read.
    ConfigUnreadable {
        /// Why.
        detail: String,
    },
    /// No script can run in the container.
    GuestUnreachable {
        /// Its image.
        image: String,
        /// What was said.
        detail: String,
    },
    /// The image is no image.
    InvalidImageReference {
        /// The image.
        image: String,
    },
    /// The machine is too small.
    NoRoom {
        /// What there is too little of.
        binding_constraint: String,
    },
    /// Not every file came out of the container.
    ArtifactCountMismatch {
        /// How many did.
        received: i64,
        /// How many there are.
        expected: i64,
    },
    /// A file came out damaged.
    ArtifactUnreadable {
        /// Its name.
        path: String,
    },
    /// The files could not be read in the container.
    GuestArtifactReadFailed {
        /// What was said.
        detail: String,
    },
    /// What only the Swift engine knows.
    #[serde(untagged)]
    Unknown(Value),
}

impl RunReason {
    /// The reason in a sentence, for people.
    #[must_use]
    pub fn describe(&self) -> String {
        match self {
            Self::Exited { code } => format!("exited with code {code}"),
            Self::TimedOut { timeout } => {
                format!("exceeded the {} timeout and was stopped", describe_seconds(timeout.0))
            }
            Self::Cancelled {} => "cancelled".to_owned(),
            Self::Interrupted {} => "interrupted: the process running it ended".to_owned(),
            Self::Skipped {
                why: SkipReason::AlreadyRunning,
            } => "skipped: an earlier run is still going (concurrency: forbid)".to_owned(),
            Self::Skipped {
                why: SkipReason::QueueFull,
            } => "skipped: the queue of waiting runs is full".to_owned(),
            Self::Missed { count, since } => {
                let runs = if *count == 1 { "run" } else { "runs" };
                let since = since.timestamp().to_iso8601();
                format!("missed {count} scheduled {runs} since {since} while kinhin was not running")
            }
            Self::Failed { failure } => failure.describe(),
            Self::Legacy { text } => text.clone(),
            Self::Unknown(value) => describe_unknown(value),
        }
    }

    /// The same reason with every text in it masked.
    #[must_use]
    pub fn redacted(self, redactor: &dyn Redactor) -> Self {
        let failure = match self {
            Self::Failed { failure } => failure,
            Self::Legacy { text } => {
                let text = redactor.redact(&text);
                return Self::Legacy { text };
            }
            other => return other,
        };
        // Every text of a failure can quote what a program said. None of the names in it changes when it is masked.
        let masked = serde_json::to_value(failure).map(|failure| mask(failure, redactor));
        let failure = masked.and_then(serde_json::from_value);
        Self::Failed {
            failure: failure.unwrap_or(Failure::DidNotStart {}),
        }
    }
}

fn mask(value: Value, redactor: &dyn Redactor) -> Value {
    match value {
        Value::String(text) => redactor.redact(&text).into(),
        Value::Array(items) => items.into_iter().map(|item| mask(item, redactor)).collect(),
        Value::Object(members) => members
            .into_iter()
            .map(|(name, value)| (name, mask(value, redactor)))
            .collect(),
        other => other,
    }
}

/// The names of the cases, from the outside to the inside.
fn describe_unknown(value: &Value) -> String {
    let mut names = Vec::new();
    let mut next = Some(value);
    while let Some((name, inner)) = next
        .and_then(Value::as_object)
        .and_then(|members| members.iter().next())
    {
        if name != "_0" {
            names.push(name.as_str());
        }
        next = Some(inner);
    }
    format!("failed ({})", names.join(": "))
}

impl Failure {
    fn describe(&self) -> String {
        match self {
            Self::TaskError { error } => error.describe(),
            Self::CouldNotLock { detail } => format!("could not lock the task: {detail}"),
            Self::CouldNotStart { detail } => format!("could not start: {detail}"),
            Self::LostTask { detail } => format!("lost the task: {detail}"),
            Self::DidNotStart {} => "did not start".to_owned(),
            Self::Unknown(value) => describe_unknown(value),
        }
    }
}

impl TaskProblem {
    /// The problem in a sentence, for people.
    #[must_use]
    pub fn describe(&self) -> String {
        match self {
            Self::IsolationUnavailable {
                is_mac_os_host: false, ..
            } => {
                "this Linux host has no Tart VMs or Apple containers, so the task was not run. Use runtime: docker, or \
                  isolation: shared with runtime: sandboxed"
                    .to_owned()
            }
            Self::IsolationUnavailable { isolation, .. } => format!(
                "isolation '{isolation}' needs a VM, a microVM or the sandbox, and on a Mac all Docker containers share \
                 one VM; the task was not run. Use runtime: tart or container, or accept the shared kernel with \
                 isolation: shared"
            ),
            Self::SecretsMissing { secrets } => {
                let secrets: Vec<_> = secrets.iter().map(MissingSecret::describe).collect();
                format!(
                    "secrets not stored: {}; store each with `kinhin task set-secret ITEM`",
                    secrets.join(", ")
                )
            }
            Self::Sandbox { problem } => problem.describe(),
            Self::Runtime { problem } => problem.describe(),
            Self::Unknown(value) => describe_unknown(value),
        }
    }
}

impl MissingSecret {
    fn describe(&self) -> String {
        let Self { env, item, detail } = self;
        let detail = detail.as_ref().map(|detail| format!(": {detail}"));
        format!("{env} ({item}){}", detail.unwrap_or_default())
    }
}

impl SandboxProblem {
    pub(crate) fn describe(&self) -> String {
        match self {
            Self::Requirement { detail } => format!(
                "the sandbox is not available, so nothing was run: {detail}. Install it with: {}",
                install_command(host::OS)
            ),
            Self::LimitUnavailable { limit } => format!(
                "{} is not available in the sandbox, so nothing was run. Use a VM runtime, or set isolation: none to run \
                 it on this {} without isolation",
                limit.summary(),
                host::OS.noun()
            ),
            Self::RelativePath { path } => format!("sandbox paths must be absolute, got '{path}'"),
            Self::SeparateUser { detail } => format!("sandbox user: {detail}"),
            Self::UsersNotInstalled { install_command } => format!(
                "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which is not \
                 installed, so nothing was run. Install it with: {install_command} (or set isolation: shared to run in the \
                 sandbox as your own user)"
            ),
            Self::UsersWrongOwner { owner } => {
                format!("sandbox user: the sandbox users are installed for {owner}, not for you")
            }
            Self::UsersNeedReinstall { install_command } => format!(
                "sandbox user: the sandbox users were installed by an older kinhin, or their files were changed, so nothing \
                 was run. Install again with: {install_command}"
            ),
            Self::UsersUseYourId {} => "sandbox user: a sandbox user has your own user id; nothing was run".to_owned(),
            Self::CouldNotClean { user, detail } => format!(
                "sandbox user: could not clean {user} ({detail}), so it was not used. Check `kinhin sandbox status`"
            ),
            Self::OwnUserOff {} => format!(
                "sandboxed tasks that run as your own user are off on this Mac, so nothing was run. Use isolation: strict \
                 with runtime: sandboxed (a separate sandbox user) or a VM, or allow them with: {ALLOW_OWN_USER}"
            ),
            Self::UsersNeedMac {} => {
                "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which a Linux \
                  host does not have, so nothing was run. Use runtime: docker, or set isolation: shared to run in the \
                  sandbox as your own user"
                    .to_owned()
            }
            Self::Unknown(value) => describe_unknown(value),
        }
    }
}

impl RuntimeProblem {
    pub(super) fn describe(&self) -> String {
        match self {
            Self::NetworkUnsupported { runtime } => {
                let place = match runtime.as_deref() {
                    Some("container") => "container",
                    Some("docker") => "Docker container",
                    _ => "Tart VM",
                };
                format!(
                    "network: cannot be enforced in a {place} (it has no host allow-list); the task was not run. \
                     Remove network:, or use runtime: sandboxed"
                )
            }
            Self::ConfigUnreadable { detail } => format!("could not read the config: {detail}"),
            Self::GuestUnreachable { image, detail } => format!(
                "could not reach the guest booted from {image}: {detail}\nThe image must be one `kinhin image prepare` \
                 built"
            ),
            Self::InvalidImageReference { image } => format!("image '{image}' is not an image reference"),
            Self::NoRoom { binding_constraint } => {
                format!("this machine has no room for the task's instance: {binding_constraint}")
            }
            Self::ArtifactCountMismatch { received, expected } => {
                format!("the guest returned {received} of {expected} artifacts")
            }
            Self::ArtifactUnreadable { path } => format!("the guest sent artifact {path} unreadably"),
            Self::GuestArtifactReadFailed { detail } => format!("reading artifacts from the guest failed: {detail}"),
            Self::Unknown(value) => describe_unknown(value),
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Timestamp;
    use serde_json::json;

    use super::*;

    struct MaskToken;

    impl Redactor for MaskToken {
        fn redact(&self, text: &str) -> String {
            text.replace("hunter22", "[REDACTED]")
        }
    }

    fn problem(problem: RuntimeProblem) -> RunReason {
        let error = TaskProblem::Runtime { problem };
        let failure = Failure::TaskError { error };
        RunReason::Failed { failure }
    }

    fn failed(error: TaskProblem) -> RunReason {
        let failure = Failure::TaskError { error };
        RunReason::Failed { failure }
    }

    /// Each reason, its JSON as Swift's synthesized coders write it, and part of what people read.
    #[allow(clippy::too_many_lines, reason = "a table, with one entry for each case")]
    fn cases() -> Vec<(RunReason, Value, &'static str)> {
        let detail = || "why".to_owned();
        let in_runtime = |value: Value| json!({"failed": {"_0": {"taskError": {"_0": {"runtime": {"_0": value}}}}}});
        let in_task = |value: Value| json!({"failed": {"_0": {"taskError": {"_0": value}}}});
        let since = Timestamp::parse_iso8601("2026-06-10T03:00:00Z").unwrap();
        let missed = |count| RunReason::Missed {
            count,
            since: since.into(),
        };
        let missed_json = |count| json!({"missed": {"count": count, "since": "2026-06-10T03:00:00Z"}});
        let skipped = |why| RunReason::Skipped { why };
        let missing = |detail| TaskProblem::SecretsMissing {
            secrets: vec![MissingSecret {
                env: "API_TOKEN".to_owned(),
                item: "report".to_owned(),
                detail,
            }],
        };
        let unavailable = |is_mac_os_host| TaskProblem::IsolationUnavailable {
            isolation: "strict".to_owned(),
            is_mac_os_host,
        };
        let network = |runtime: Option<&str>| RuntimeProblem::NetworkUnsupported {
            runtime: runtime.map(str::to_owned),
        };
        let failure = |failure| RunReason::Failed { failure };
        vec![
            (
                RunReason::Exited { code: 3 },
                json!({"exited": {"code": 3}}),
                "exited with code 3",
            ),
            (
                RunReason::TimedOut { timeout: Seconds(1800) },
                json!({"timedOut": {"timeout": 1800}}),
                "exceeded the 30m timeout and was stopped",
            ),
            (RunReason::Cancelled {}, json!({"cancelled": {}}), "cancelled"),
            (
                RunReason::Interrupted {},
                json!({"interrupted": {}}),
                "interrupted: the process running it ended",
            ),
            (
                skipped(SkipReason::AlreadyRunning),
                json!({"skipped": {"_0": "alreadyRunning"}}),
                "skipped: an earlier run is still going (concurrency: forbid)",
            ),
            (
                skipped(SkipReason::QueueFull),
                json!({"skipped": {"_0": "queueFull"}}),
                "skipped: the queue of waiting runs is full",
            ),
            (
                missed(1),
                missed_json(1),
                "missed 1 scheduled run since 2026-06-10T03:00:00Z while kinhin was not running",
            ),
            (missed(2), missed_json(2), "missed 2 scheduled runs since"),
            (
                RunReason::Legacy { text: detail() },
                json!({"legacy": {"_0": "why"}}),
                "why",
            ),
            (
                failure(Failure::CouldNotLock { detail: detail() }),
                json!({"failed": {"_0": {"couldNotLock": {"detail": "why"}}}}),
                "could not lock the task: why",
            ),
            (
                failure(Failure::CouldNotStart { detail: detail() }),
                json!({"failed": {"_0": {"couldNotStart": {"detail": "why"}}}}),
                "could not start: why",
            ),
            (
                failure(Failure::LostTask { detail: detail() }),
                json!({"failed": {"_0": {"lostTask": {"detail": "why"}}}}),
                "lost the task: why",
            ),
            (
                failure(Failure::DidNotStart {}),
                json!({"failed": {"_0": {"didNotStart": {}}}}),
                "did not start",
            ),
            (
                failed(unavailable(false)),
                in_task(json!({"isolationUnavailable": {"_0": "strict", "isMacOSHost": false}})),
                "this Linux host has no Tart VMs or Apple containers",
            ),
            (
                failed(unavailable(true)),
                in_task(json!({"isolationUnavailable": {"_0": "strict", "isMacOSHost": true}})),
                "isolation 'strict' needs a VM, a microVM or the sandbox",
            ),
            (
                failed(missing(None)),
                in_task(json!({"secretsMissing": {"_0": [{"env": "API_TOKEN", "item": "report"}]}})),
                "secrets not stored: API_TOKEN (report); store each with",
            ),
            (
                failed(missing(Some(detail()))),
                in_task(json!({"secretsMissing": {"_0": [{"env": "API_TOKEN", "item": "report", "detail": "why"}]}})),
                "secrets not stored: API_TOKEN (report): why; store",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::UsersNeedMac {},
                }),
                in_task(json!({"sandbox": {"_0": {"usersNeedMac": {}}}})),
                "sandbox user: isolation: strict with runtime: sandboxed",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::SeparateUser { detail: detail() },
                }),
                in_task(json!({"sandbox": {"_0": {"separateUser": {"detail": "why"}}}})),
                "sandbox user: why",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::UsersNotInstalled {
                        install_command: detail(),
                    },
                }),
                in_task(json!({"sandbox": {"_0": {"usersNotInstalled": {"installCommand": "why"}}}})),
                "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which is not installed",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::UsersWrongOwner { owner: detail() },
                }),
                in_task(json!({"sandbox": {"_0": {"usersWrongOwner": {"owner": "why"}}}})),
                "sandbox user: ",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::UsersNeedReinstall {
                        install_command: detail(),
                    },
                }),
                in_task(json!({"sandbox": {"_0": {"usersNeedReinstall": {"installCommand": "why"}}}})),
                "sandbox user: ",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::UsersUseYourId {},
                }),
                in_task(json!({"sandbox": {"_0": {"usersUseYourID": {}}}})),
                "sandbox user: ",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::CouldNotClean {
                        user: detail(),
                        detail: detail(),
                    },
                }),
                in_task(json!({"sandbox": {"_0": {"couldNotClean": {"user": "why", "detail": "why"}}}})),
                "sandbox user: ",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::OwnUserOff {},
                }),
                in_task(json!({"sandbox": {"_0": {"ownUserOff": {}}}})),
                "sandboxed tasks that run as your own user are off",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::Requirement { detail: detail() },
                }),
                in_task(json!({"sandbox": {"_0": {"requirement": {"detail": "why"}}}})),
                "the sandbox is not available, so nothing was run: why. Install it with: ",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::LimitUnavailable {
                        limit: SandboxLimit::Simulator,
                    },
                }),
                in_task(json!({"sandbox": {"_0": {"limitUnavailable": {"_0": "simulator"}}}})),
                "the iOS Simulator is not available in the sandbox, so nothing was run. Use a VM runtime",
            ),
            (
                failed(TaskProblem::Sandbox {
                    problem: SandboxProblem::RelativePath { path: "x".to_owned() },
                }),
                in_task(json!({"sandbox": {"_0": {"relativePath": {"_0": "x"}}}})),
                "sandbox paths must be absolute, got 'x'",
            ),
            (
                problem(network(None)),
                in_runtime(json!({"networkUnsupported": {}})),
                "network: cannot be enforced in a Tart VM (",
            ),
            (
                problem(network(Some("container"))),
                in_runtime(json!({"networkUnsupported": {"runtime": "container"}})),
                "network: cannot be enforced in a container (",
            ),
            (
                problem(network(Some("docker"))),
                in_runtime(json!({"networkUnsupported": {"runtime": "docker"}})),
                "network: cannot be enforced in a Docker container (",
            ),
            (
                problem(RuntimeProblem::ConfigUnreadable { detail: detail() }),
                in_runtime(json!({"configUnreadable": {"detail": "why"}})),
                "could not read the config: why",
            ),
            (
                problem(RuntimeProblem::GuestUnreachable {
                    image: "ci".to_owned(),
                    detail: detail(),
                }),
                in_runtime(json!({"guestUnreachable": {"image": "ci", "detail": "why"}})),
                "could not reach the guest booted from ci: why\n",
            ),
            (
                problem(RuntimeProblem::InvalidImageReference { image: "-x".to_owned() }),
                in_runtime(json!({"invalidImageReference": {"image": "-x"}})),
                "image '-x' is not an image reference",
            ),
            (
                problem(RuntimeProblem::NoRoom {
                    binding_constraint: detail(),
                }),
                in_runtime(json!({"noRoom": {"bindingConstraint": "why"}})),
                "this machine has no room for the task's instance: why",
            ),
            (
                problem(RuntimeProblem::ArtifactCountMismatch {
                    received: 1,
                    expected: 2,
                }),
                in_runtime(json!({"artifactCountMismatch": {"received": 1, "expected": 2}})),
                "the guest returned 1 of 2 artifacts",
            ),
            (
                problem(RuntimeProblem::ArtifactUnreadable { path: "a".to_owned() }),
                in_runtime(json!({"artifactUnreadable": {"path": "a"}})),
                "the guest sent artifact a unreadably",
            ),
            (
                problem(RuntimeProblem::GuestArtifactReadFailed { detail: detail() }),
                in_runtime(json!({"guestArtifactReadFailed": {"detail": "why"}})),
                "reading artifacts from the guest failed: why",
            ),
        ]
    }

    #[test]
    fn every_reason_reads_and_writes_as_in_swift() {
        for (reason, json, text) in cases() {
            assert_eq!(serde_json::to_value(&reason).unwrap(), json);
            assert_eq!(serde_json::from_value::<RunReason>(json).unwrap(), reason);
            assert_eq!(reason.describe().get(..text.len()), Some(text));
        }
    }

    #[test]
    fn what_only_swift_knows_stays_and_names_its_cases() {
        let sandbox = json!({"limitUnavailable": {"_0": "network"}});
        let runtime = json!({"invalidImage": {"image": "ci", "problem": {"empty": {}}}});
        for (json, text) in [
            (json!({"paused": {"by": "someone"}}), "failed (paused: by)"),
            (json!({"failed": {"_0": {"lostWill": {}}}}), "failed (lostWill)"),
            (
                json!({"failed": {"_0": {"taskError": {"_0": {"store": {"_0": {"writeFailed": {}}}}}}}}),
                "failed (store: writeFailed)",
            ),
            (
                json!({"failed": {"_0": {"taskError": {"_0": {"sandbox": {"_0": sandbox}}}}}}),
                "failed (limitUnavailable)",
            ),
            (
                json!({"failed": {"_0": {"taskError": {"_0": {"runtime": {"_0": runtime}}}}}}),
                "failed (invalidImage: image)",
            ),
        ] {
            let reason: RunReason = serde_json::from_value(json.clone()).unwrap();
            assert_eq!(reason.describe(), text);
            assert_eq!(serde_json::to_value(&reason).unwrap(), json);
        }
    }

    #[test]
    fn a_timeout_of_swift_is_a_floating_point_number() {
        for (written, expected) in [("90.0", 90), ("90", 90), ("-1", 0)] {
            assert_eq!(serde_json::from_str::<Seconds>(written).unwrap(), Seconds(expected));
        }
    }

    #[test]
    fn every_text_is_masked() {
        let legacy = RunReason::Legacy {
            text: "token hunter22".to_owned(),
        };
        assert_eq!(legacy.redacted(&MaskToken).describe(), "token [REDACTED]");
        let count = RunReason::Exited { code: 3 };
        assert_eq!(count.clone().redacted(&MaskToken), count);
        let secrets = vec![MissingSecret {
            env: "API_TOKEN".to_owned(),
            item: "report".to_owned(),
            detail: Some("no hunter22 here".to_owned()),
        }];
        let missing = failed(TaskProblem::SecretsMissing { secrets }).redacted(&MaskToken);
        assert!(missing.describe().contains("(report): no [REDACTED] here;"));
        // Numbers stay.
        let mismatch = problem(RuntimeProblem::ArtifactCountMismatch {
            received: 1,
            expected: 2,
        });
        assert_eq!(mismatch.clone().redacted(&MaskToken), mismatch);
    }
}
