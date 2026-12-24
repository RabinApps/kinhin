//! What Buildkite is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_root;

/// Where the REST API is.
const API: &str = "https://api.buildkite.com";
/// Where the API for agents is, which also hands out single jobs.
const AGENT_API: &str = "https://agent.buildkite.com";

/// A token, and the cluster of an organization that it is used on.
#[derive(Clone, Debug)]
pub struct BuildkiteCredentials {
    pub(super) unified: ForgeCredentials,
    pub(super) api: Url,
    pub(super) agent_api: Url,
}

impl BuildkiteCredentials {
    /// `scope` is `org-slug/cluster`, with the name or the id of the cluster. It is empty only while the user has yet to
    /// pick one: the client can then do nothing but list what there is. `server` is another place than Buildkite's own
    /// to send the requests to, which only tests need.
    ///
    /// # Errors
    /// [`Error::InvalidBuildkiteScope`] when `scope` is no such thing, or cannot be reached at `server`.
    pub fn new(token: Secret<String>, scope: impl Into<String>, server: Option<&str>) -> Result<Self, Error> {
        let scope = scope.into();
        let is_usable = scope.is_empty() || parts(&scope).is_some();
        let apis = server_root(server.unwrap_or(API), false).zip(server_root(server.unwrap_or(AGENT_API), false));
        let Some((api, agent_api)) = apis.filter(|_| is_usable) else {
            return Err(Error::InvalidBuildkiteScope(scope));
        };
        Ok(Self {
            unified: ForgeCredentials {
                forge: ForgeId::Buildkite,
                token,
                scope,
                instance: None,
            },
            api,
            agent_api,
        })
    }

    /// The slug of the organization and the name or the id of its cluster.
    ///
    /// # Errors
    /// [`Error::InvalidBuildkiteScope`] while the user has yet to pick one.
    pub(super) fn parts(&self) -> Result<(&str, &str), Error> {
        let scope = &self.unified.scope;
        parts(scope).ok_or_else(|| Error::InvalidBuildkiteScope(scope.clone()))
    }

    /// The slug of the organization, which is empty while the user has yet to pick one.
    pub(super) fn organization(&self) -> &str {
        parts(&self.unified.scope).map_or("", |(organization, _)| organization)
    }
}

/// The slug has small letters, digits and `-`. A cluster can have any name that is not blank.
fn parts(scope: &str) -> Option<(&str, &str)> {
    let (organization, cluster) = scope.split_once('/')?;
    let is_slug = |c: char| c.is_lowercase() || c.is_numeric() || c == '-';
    let cluster = cluster.trim();
    let is_scope = !organization.is_empty() && organization.chars().all(is_slug) && !cluster.is_empty();
    is_scope.then_some((organization, cluster))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn credentials(scope: &str, server: Option<&str>) -> Result<BuildkiteCredentials, Error> {
        BuildkiteCredentials::new(Secret::new("bkua".to_owned()), scope, server)
    }

    // BuildkiteClientTests.testScopeIsOrgSlugAndCluster
    #[test]
    fn a_scope_is_an_organization_and_a_cluster() {
        for (scope, organization, cluster) in [
            ("acme/Mac Fleet", "acme", "Mac Fleet"),
            ("acme-2/ a/b ", "acme-2", "a/b"),
        ] {
            let credentials = credentials(scope, None).unwrap();
            assert_eq!(credentials.parts().unwrap(), (organization, cluster));
            assert_eq!(credentials.organization(), organization);
            assert_eq!(credentials.api.as_str(), "https://api.buildkite.com/");
            assert_eq!(credentials.agent_api.as_str(), "https://agent.buildkite.com/");
        }
        for bad in ["acme", "acme/ ", "Acme/default", "/default", "ac.me/default"] {
            let error = credentials(bad, None).unwrap_err();
            assert!(matches!(error, Error::InvalidBuildkiteScope(scope) if scope == bad));
        }
        let unpicked = credentials("", None).unwrap();
        assert!(unpicked.parts().is_err() && unpicked.organization().is_empty());
        assert!(credentials("acme/a", Some("http://example.com")).is_err());
    }
}
