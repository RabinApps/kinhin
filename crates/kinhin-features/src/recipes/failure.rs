//! What the service says when it refuses. `RecipeServiceFailure.swift`.

use std::fmt;

use kinhin_core::redact::LogRedactor;
use kinhin_core::terminal::sanitize;
use serde::Deserialize;
use serde_json::Value;

/// The most of a server's message that is shown, in characters.
const MESSAGE_LIMIT: usize = 400;

/// What to act on.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum ServiceCode {
    /// The body, the name or the version is not valid.
    InvalidRequest,
    /// The hash is not that of what was sent.
    HashMismatch,
    /// There is no sign-in, or it is no longer valid.
    Unauthenticated,
    /// The caller's role does not allow it.
    Forbidden,
    /// There is no such thing, or the caller may not know of it.
    NotFound,
    /// The route does not take this method.
    MethodNotAllowed,
    /// Someone saved a newer version.
    VersionConflict,
    /// The image names chunks that are not stored.
    MissingChunks,
    /// The workspace has no room.
    StorageFull,
    /// The workspace has as many recipes as it can.
    RecipeLimit,
    /// It is over a limit.
    PayloadTooLarge,
    /// It is no recipe that the service accepts.
    InvalidRecipe,
    /// It is no image that the service accepts.
    InvalidImage,
    /// The service failed itself.
    InternalError,
    /// What is stored cannot be opened.
    StorageUnavailable,
    /// The Relay cannot say who is calling.
    SignInUnavailable,
}

impl ServiceCode {
    /// What a code that this version does not know, or none, means.
    const fn of_status(status: u16) -> Self {
        match status {
            401 => Self::Unauthenticated,
            403 => Self::Forbidden,
            404 => Self::NotFound,
            405 => Self::MethodNotAllowed,
            413 => Self::PayloadTooLarge,
            422 => Self::InvalidRecipe,
            503 => Self::StorageUnavailable,
            // 409 too: which of its codes it is decides what a client does, and the status alone does not say.
            400..=499 => Self::InvalidRequest,
            _ => Self::InternalError,
        }
    }

    const fn advice(self) -> Option<&'static str> {
        match self {
            Self::Unauthenticated => Some("Sign in again with: kinhin recipe login"),
            Self::NotFound => Some("Check the name with: kinhin recipe list"),
            Self::RecipeLimit => Some("Delete one you no longer need with: kinhin recipe delete NAME"),
            Self::StorageFull => {
                Some("Make room by deleting a finished image nobody needs with: kinhin recipe delete NAME --image")
            }
            Self::PayloadTooLarge => Some("Shorten the setup script."),
            Self::InternalError | Self::StorageUnavailable | Self::SignInUnavailable => Some("Try again later."),
            _ => None,
        }
    }
}

/// A failure that the service reported. Its `Display` is the message, and what to do about it where the code says.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ServiceFailure {
    /// What to act on.
    pub code: ServiceCode,
    /// The status of the answer.
    pub status: u16,
    /// What to show.
    pub message: String,
    /// The newest version that the service has, with [`ServiceCode::VersionConflict`]; 0 when the recipe was deleted.
    pub latest_version: Option<u64>,
    /// The chunks that the service does not have, with [`ServiceCode::MissingChunks`].
    pub(super) missing: Vec<String>,
}

#[derive(Default, Deserialize)]
#[serde(default)]
struct Failure {
    code: Value,
    message: Value,
    details: Value,
}

#[derive(Deserialize)]
struct Envelope {
    error: Failure,
}

impl ServiceFailure {
    /// A proxy or a server that broke answers in its own words: then only the status is known.
    pub(super) fn read(status: u16, body: &[u8], redactor: &LogRedactor) -> Self {
        let failure = serde_json::from_slice(body).map(|envelope: Envelope| envelope.error);
        let Failure { code, message, details } = failure.unwrap_or_default();
        let said = redactor.head(message.as_str().unwrap_or_default(), MESSAGE_LIMIT);
        let said = sanitize(&said).trim().to_owned();
        let missing = details.get("missing").and_then(Value::as_array).into_iter().flatten();
        Self {
            code: serde_json::from_value(code).unwrap_or(ServiceCode::of_status(status)),
            status,
            message: if said.is_empty() {
                format!("The server answered with status {status}.")
            } else {
                said
            },
            latest_version: details.get("latestVersion").and_then(Value::as_u64),
            missing: missing.filter_map(Value::as_str).map(str::to_owned).collect(),
        }
    }
}

impl fmt::Display for ServiceFailure {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.message)?;
        let Some(advice) = self.code.advice() else {
            return Ok(());
        };
        let end = if self.message.ends_with(['.', '!', '?']) {
            " "
        } else {
            ". "
        };
        write!(f, "{end}{advice}")
    }
}
