//! What the engine implements to serve calls.

use std::error::Error;

use async_trait::async_trait;
use kinhin_schema::Base64Json;
use kinhin_schema::rpc::RpcMethod;
use serde::Serialize;

use crate::Call;

/// Carries out calls. The engine implements it with one `match` over [`Call`].
///
/// The server calls it from many tasks at once, but never with two changes at a time: those come one after another, in
/// the order in which they arrived. `ping` and `logs` never reach it.
///
/// A call is never cancelled. One that takes longer than [`Limits::handler`](crate::Limits::handler) is answered with a
/// timeout and runs on; a change that never ends also holds up every change after it, so a handler puts its own limit on
/// anything that can hang. One that panics is answered with an error.
#[async_trait]
pub trait Handler: Send + Sync {
    /// The methods it serves besides `ping` and `logs`. The daemon advertises them, and answers any other method as a
    /// daemon from before that method would.
    fn methods(&self) -> &[RpcMethod] {
        RpcMethod::KNOWN
    }

    /// Those of [`methods`](Self::methods) that it only refuses, saying that this version does not have the feature. The
    /// daemon does not advertise them. It still passes them on, because the answer of an older daemon would tell the user
    /// to update.
    fn unported(&self) -> &[RpcMethod] {
        &[]
    }

    /// Carries out `call`.
    async fn handle(&self, call: Call) -> Result<Answer, Refusal>;
}

/// A successful answer, with or without a payload.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Answer(Option<Base64Json>);

impl Answer {
    /// An answer that only says that it was done, or that there is nothing to show.
    #[must_use]
    pub const fn empty() -> Self {
        Self(None)
    }

    /// An answer that carries `payload`, a type of [`kinhin_schema::rpc`].
    ///
    /// # Errors
    ///
    /// When `payload` has no JSON form.
    pub fn with(payload: &impl Serialize) -> Result<Self, Refusal> {
        Ok(Self(Some(Base64Json::from_document(serde_json::to_vec(payload)?))))
    }

    pub(crate) fn into_payload(self) -> Option<Base64Json> {
        self.0
    }
}

/// Why a call was not carried out, in the words the client gets. It is an answer, not an error: any error turns into one
/// with `?`, by its message.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Refusal(String);

impl Refusal {
    /// A refusal with this reason.
    pub fn new(reason: impl Into<String>) -> Self {
        Self(reason.into())
    }

    /// The reason.
    #[must_use]
    pub fn reason(&self) -> &str {
        &self.0
    }

    /// The reason.
    #[must_use]
    pub fn into_reason(self) -> String {
        self.0
    }
}

impl<E: Error> From<E> for Refusal {
    fn from(error: E) -> Self {
        Self(error.to_string())
    }
}
