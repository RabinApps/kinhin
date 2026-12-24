//! What GitHub is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, RedactedText, Redactor, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_root;

/// Where an account without an `instance` is.
const GITHUB: &str = "https://github.com";

/// A GitHub, a token for it and the scope the token is used on.
#[derive(Clone, Debug)]
pub struct GitHubCredentials {
    pub(super) unified: ForgeCredentials,
    /// Where the REST API is, without a slash at the end of its path.
    pub(super) api: Url,
    /// Where people and runners go.
    web: String,
    /// The same as an address.
    pub(super) root: Url,
}

impl GitHubCredentials {
    /// `scope` is `owner/name` for one repository or the name of an organization. It is empty only while the user has
    /// yet to pick one: the client can then do nothing but list the repositories. `instance` is the address of an
    /// Enterprise Server or a `ghe.com` host, `None` for github.com. Plain http is only for this machine, unless
    /// `allow_insecure_http`: the token then travels readable.
    ///
    /// # Errors
    /// [`Error::InvalidGitHubInstance`] when `instance` is no such address, and [`Error::InvalidGitHubScope`].
    pub fn new(
        token: Secret<String>,
        scope: impl Into<String>,
        instance: Option<&str>,
        allow_insecure_http: bool,
        redactor: &dyn Redactor,
    ) -> Result<Self, Error> {
        let address = instance.unwrap_or(GITHUB);
        let Some(root) = server_root(address, allow_insecure_http) else {
            return Err(Error::InvalidGitHubInstance(RedactedText::new(address, redactor)));
        };
        let scope = scope.into();
        let is_valid = scope.is_empty() || is_name(&scope) || is_repository(&scope);
        if !is_valid {
            return Err(Error::InvalidGitHubScope(scope));
        }
        Ok(Self {
            unified: ForgeCredentials {
                forge: ForgeId::GitHub,
                token,
                scope,
                instance: instance.map(str::to_owned),
            },
            api: api_of(root.clone()),
            web: root.origin().ascii_serialization(),
            root,
        })
    }

    pub(super) fn scope(&self) -> &str {
        &self.unified.scope
    }

    /// The repository the scope names; `None` for an organization.
    pub(super) fn repository(&self) -> Option<&str> {
        Some(self.scope()).filter(|scope| scope.contains('/'))
    }

    /// `acme` for `acme/web`, and for `acme`.
    pub(super) fn owner(&self) -> &str {
        self.scope().split('/').next().unwrap_or_default()
    }

    /// The path of the scope's Actions API.
    pub(super) fn actions_path(&self) -> String {
        let kind = if self.repository().is_some() { "repos" } else { "orgs" };
        format!("/{kind}/{}/actions", self.scope())
    }

    /// Where people sign in, such as `https://github.com`.
    pub(super) fn web(&self) -> &str {
        &self.web
    }

    /// Whether this is another GitHub than github.com.
    pub(super) fn is_enterprise(&self) -> bool {
        self.web != GITHUB
    }

    /// What runners register at: the page of the repository or organization.
    pub(super) fn registration_url(&self) -> String {
        format!("{}/{}", self.web, self.scope())
    }
}

/// The API of the GitHub at `root`: on a host of its own for those GitHub runs, else below `/api/v3`.
fn api_of(mut root: Url) -> Url {
    let host = root.host_str().unwrap_or_default().to_owned();
    if host == "github.com" || host.ends_with(".ghe.com") {
        return server_root(&format!("https://api.{host}"), false).unwrap_or(root);
    }
    root.set_path("/api/v3");
    root
}

/// Whether `name` can be the name of an owner or a repository. It becomes part of a path, which it must not change.
fn is_name(name: &str) -> bool {
    let is_plain = |c: char| c.is_ascii_alphanumeric() || "._-".contains(c);
    !["", ".", ".."].contains(&name) && name.chars().all(is_plain)
}

/// Whether `name` is an `owner/name` that can be part of a path.
pub(super) fn is_repository(name: &str) -> bool {
    name.split_once('/')
        .is_some_and(|(owner, name)| is_name(owner) && is_name(name))
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Plain;

    impl Redactor for Plain {
        fn redact(&self, text: &str) -> String {
            text.to_owned()
        }
    }

    fn credentials(scope: &str, instance: Option<&str>) -> Result<GitHubCredentials, Error> {
        GitHubCredentials::new(Secret::new("token".to_owned()), scope, instance, false, &Plain)
    }

    // ConfigTests, the API base, the web base and the configure URL
    #[test]
    fn every_github_has_its_api_and_its_pages() {
        for (instance, scope, api, page) in [
            (
                None,
                "acme/web",
                "https://api.github.com/",
                "https://github.com/acme/web",
            ),
            (None, "acme", "https://api.github.com/", "https://github.com/acme"),
            (
                Some("https://github.com"),
                "acme",
                "https://api.github.com/",
                "https://github.com/acme",
            ),
            (
                Some("https://octo.ghe.com/"),
                "acme",
                "https://api.octo.ghe.com/",
                "https://octo.ghe.com/acme",
            ),
            (
                Some("https://github.example.com:8443"),
                "acme/web",
                "https://github.example.com:8443/api/v3",
                "https://github.example.com:8443/acme/web",
            ),
            (
                Some("http://127.0.0.1:3000"),
                "acme",
                "http://127.0.0.1:3000/api/v3",
                "http://127.0.0.1:3000/acme",
            ),
        ] {
            let credentials = credentials(scope, instance).unwrap();
            assert_eq!(credentials.api.as_str(), api);
            assert_eq!(credentials.registration_url(), page);
        }
    }

    // ConfigTests, the addresses that are refused; HostileForgeInputTests, the scopes
    #[test]
    fn an_address_or_scope_that_would_change_a_request_is_refused() {
        for bad in [
            "https://github.example.com/api/v3",
            "http://github.example.com",
            "github.example.com",
        ] {
            let error = credentials("acme", Some(bad)).unwrap_err();
            assert!(
                error
                    .to_string()
                    .starts_with(&format!("invalid GitHub enterprise instance URL: {bad}. "))
            );
        }
        for bad in ["a/b/c", "a/", "/b", "../b", "a/..", ".", "a?b", "a b", "a%2Fb", "ä"] {
            let error = credentials(bad, None).unwrap_err();
            assert!(
                error
                    .to_string()
                    .starts_with(&format!("GitHub HTTP 0: invalid scope spec {bad} "))
            );
        }
    }

    // GitHubClientTests, repository and organization scope
    #[test]
    fn a_scope_is_a_repository_or_an_organization() {
        for (scope, repository, owner, actions) in [
            ("acme/web.js", Some("acme/web.js"), "acme", "/repos/acme/web.js/actions"),
            ("acme-2", None, "acme-2", "/orgs/acme-2/actions"),
        ] {
            let credentials = credentials(scope, None).unwrap();
            assert_eq!((credentials.repository(), credentials.owner()), (repository, owner));
            assert_eq!(credentials.actions_path(), actions);
        }
    }
}
