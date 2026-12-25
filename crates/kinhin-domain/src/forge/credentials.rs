//! What a forge is reached with, and how its runners get theirs.

use crate::{ForgeId, Secret, Timestamp};

/// Unified credential set across forges: the forge, its token, the scope it serves, and the instance URL.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ForgeCredentials {
    /// The forge.
    pub forge: ForgeId,
    /// The API token.
    pub token: Secret<String>,
    /// `owner/name` (one repository) or an org name; any depth on GitLab.
    pub scope: String,
    /// The instance base URL; `None` on a forge's single hosted instance.
    pub instance: Option<String>,
}

impl ForgeCredentials {
    /// What tells the server from every other one: its URL, or the forge itself where it has only one.
    #[must_use]
    pub fn server(&self) -> &str {
        self.instance.as_deref().unwrap_or(self.forge.as_str())
    }
}

/// How a forge hands out runner registration credentials.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ForgeRegistration {
    /// One short-lived token shared by every runner (GitHub, about an hour); the engine caches it per account.
    SharedShortLived,
    /// One long-lived token captured when the forge was built (Gitea family).
    SharedLongLived,
    /// A runner is created on the forge per runner name, each with its own token (GitLab): see
    /// [`Forge::registration_tokens`](crate::Forge::registration_tokens).
    PerRunner,
    /// GitHub Runner Scale Set runners authenticate with a generated config: see [`JitForge`](crate::JitForge).
    JitConfig,
}

/// What tells the engine that an ephemeral instance's jobs are done.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ForgeExitSemantics {
    /// Runners deregister themselves after their job (GitHub `--ephemeral`): the instance goes once every runner has come
    /// and gone.
    Deregisters,
    /// Runner daemons stay registered (Gitea family): "busy, then idle for a grace period" is the job-done signal.
    IdleGrace,
}

/// A registration token and when it stops working.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RegistrationToken {
    /// The token.
    pub token: Secret<String>,
    /// Its expiry, when the forge reported one.
    pub expires_at: Option<Timestamp>,
}
