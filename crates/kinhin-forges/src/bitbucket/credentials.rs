//! What Bitbucket is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_root;

/// Where the REST API is.
const API: &str = "https://api.bitbucket.org";

/// A workspace or repository access token, and what it is used on. An app password cannot manage runners.
#[derive(Clone, Debug)]
pub struct BitbucketCredentials {
    pub(super) unified: ForgeCredentials,
    pub(super) api: Url,
}

/// Where the runners of an account are.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Scope<'a> {
    pub(super) workspace: &'a str,
    /// The slug of the one repository; `None` for the whole workspace.
    pub(super) repository: Option<&'a str>,
}

impl BitbucketCredentials {
    /// `scope` is `workspace` or `workspace/repo-slug`. `server` is another place than Bitbucket's own to send the requests
    /// to, which only tests need.
    ///
    /// # Errors
    /// [`Error::InvalidBitbucketScope`] when `scope` is no such thing, or cannot be reached at `server`.
    pub fn new(token: Secret<String>, scope: impl Into<String>, server: Option<&str>) -> Result<Self, Error> {
        let scope = scope.into();
        let is_usable = Scope::of(&scope).is_usable();
        let Some(api) = server_root(server.unwrap_or(API), false).filter(|_| is_usable) else {
            return Err(Error::InvalidBitbucketScope(scope));
        };
        Ok(Self {
            unified: ForgeCredentials {
                forge: ForgeId::Bitbucket,
                token,
                scope,
                instance: None,
            },
            api,
        })
    }

    pub(super) fn scope(&self) -> Scope<'_> {
        Scope::of(&self.unified.scope)
    }
}

impl<'a> Scope<'a> {
    fn of(scope: &'a str) -> Self {
        let parts = scope.split_once('/');
        Self {
            workspace: parts.map_or(scope, |(workspace, _)| workspace),
            repository: parts.map(|(_, repository)| repository),
        }
    }

    /// Whether each part is a slug: small letters, digits, `-`, `_` and `.`. An address drops the parts `.` and `..`.
    fn is_usable(self) -> bool {
        let is_allowed = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || matches!(c, '-' | '_' | '.');
        let is_slug = |slug: &str| slug.chars().all(is_allowed) && !matches!(slug, "" | "." | "..");
        is_slug(self.workspace) && self.repository.is_none_or(is_slug)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // BitbucketClientTests.testScopeValidationAndParts
    #[test]
    fn a_scope_is_a_workspace_or_a_repository_in_it() {
        let credentials = |scope: &str, server| BitbucketCredentials::new(Secret::new("t".to_owned()), scope, server);
        for (scope, workspace, repository) in [("acme", "acme", None), ("acme/api-2.x", "acme", Some("api-2.x"))] {
            let credentials = credentials(scope, None).unwrap();
            assert_eq!(credentials.scope(), Scope { workspace, repository });
            assert_eq!(credentials.api.as_str(), "https://api.bitbucket.org/");
        }
        for bad in ["", "acme/", "/api", "ACME/api", "acme/a/b", "acme/..", ".", "é"] {
            let error = credentials(bad, None).unwrap_err();
            assert!(matches!(error, Error::InvalidBitbucketScope(scope) if scope == bad));
        }
        assert!(credentials("acme", Some("http://example.com")).is_err());
    }
}
