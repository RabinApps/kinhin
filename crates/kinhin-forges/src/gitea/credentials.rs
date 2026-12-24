//! What a Gitea or Forgejo server is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, RedactedText, Redactor, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_root;

/// Which of the two servers an account is on.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GiteaServer {
    /// Gitea.
    Gitea,
    /// Forgejo.
    Forgejo,
}

impl GiteaServer {
    /// Its forge.
    #[must_use]
    pub const fn forge(self) -> ForgeId {
        match self {
            Self::Gitea => ForgeId::Gitea,
            Self::Forgejo => ForgeId::Forgejo,
        }
    }
}

/// One server, a token for it and the scope the token is used on.
#[derive(Clone, Debug)]
pub struct GiteaCredentials {
    pub(super) server: GiteaServer,
    pub(super) unified: ForgeCredentials,
    pub(super) root: Url,
}

impl GiteaCredentials {
    /// `scope` is `owner/name` for one repository or the name of an organization. `instance` is the address of the server,
    /// such as `https://gitea.example.com`. Plain http is only for this machine, unless `allow_insecure_http`: the token
    /// then travels readable.
    ///
    /// # Errors
    /// [`Error::InvalidGiteaInstance`] when `instance` is no such address.
    pub fn new(
        server: GiteaServer,
        token: Secret<String>,
        scope: impl Into<String>,
        instance: &str,
        allow_insecure_http: bool,
        redactor: &dyn Redactor,
    ) -> Result<Self, Error> {
        let Some(root) = server_root(instance, allow_insecure_http) else {
            return Err(Error::InvalidGiteaInstance(RedactedText::new(instance, redactor)));
        };
        Ok(Self {
            server,
            unified: ForgeCredentials {
                forge: server.forge(),
                token,
                scope: scope.into(),
                instance: Some(instance.to_owned()),
            },
            root,
        })
    }

    /// The repository the scope names; `None` for an organization.
    pub(super) fn repository(&self) -> Option<&str> {
        Some(self.unified.scope.as_str()).filter(|scope| scope.contains('/'))
    }

    /// The path of the scope's Actions API.
    pub(super) fn actions_path(&self) -> String {
        let kind = if self.repository().is_some() { "repos" } else { "orgs" };
        format!("/api/v1/{kind}/{}/actions", self.unified.scope)
    }
}
