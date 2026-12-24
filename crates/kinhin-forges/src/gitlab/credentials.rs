//! What a GitLab server is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, RedactedText, Redactor, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_base;

/// Where an account without an `instance` is.
const GITLAB: &str = "https://gitlab.com";

/// One server, a token for it and the scope the token is used on.
#[derive(Clone, Debug)]
pub struct GitLabCredentials {
    pub(super) unified: ForgeCredentials,
    /// The address without a slash at its end, as runners get it.
    pub(super) instance: String,
    /// Where the REST API is.
    pub(super) api: Url,
}

impl GitLabCredentials {
    /// `scope` is the path of a project or a group. Which of the two, only the server knows. It is empty only while the
    /// user has yet to pick one: the client can then do nothing but list what there is. `instance` is the address of the
    /// server, which may be below a path, and `None` for gitlab.com. Plain http is only for this machine, unless
    /// `allow_insecure_http`: the token then travels readable.
    ///
    /// # Errors
    /// [`Error::InvalidGitLabInstance`] when `instance` is no such address.
    pub fn new(
        token: Secret<String>,
        scope: impl Into<String>,
        instance: Option<&str>,
        allow_insecure_http: bool,
        redactor: &dyn Redactor,
    ) -> Result<Self, Error> {
        let instance = instance.unwrap_or(GITLAB);
        let names_api = |url: &Url| url.path().split('/').any(|part| part == "api");
        let base = server_base(instance, allow_insecure_http).filter(|url| !names_api(url));
        let Some(mut api) = base else {
            return Err(Error::InvalidGitLabInstance(RedactedText::new(instance, redactor)));
        };
        api.set_path(&format!("{}/api/v4", api.path().trim_end_matches('/')));
        Ok(Self {
            unified: ForgeCredentials {
                forge: ForgeId::GitLab,
                token,
                scope: scope.into(),
                instance: Some(instance.to_owned()),
            },
            instance: instance.trim_end_matches('/').to_owned(),
            api,
        })
    }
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

    fn credentials(instance: Option<&str>, allow_insecure_http: bool) -> Result<GitLabCredentials, Error> {
        let token = Secret::new("glpat".to_owned());
        GitLabCredentials::new(token, "acme/api", instance, allow_insecure_http, &Plain)
    }

    // GitLabClientTests.testURLsEncodeNestedPathsAndKeepRelativeRoots and testInstanceValidation
    #[test]
    fn a_server_may_be_below_a_path() {
        for (instance, is_insecure, address, api) in [
            (None, false, "https://gitlab.com", "https://gitlab.com/api/v4"),
            (
                Some("https://example.com/gitlab/"),
                false,
                "https://example.com/gitlab",
                "https://example.com/gitlab/api/v4",
            ),
            (
                Some("http://10.0.0.5:8080/gitlab"),
                true,
                "http://10.0.0.5:8080/gitlab",
                "http://10.0.0.5:8080/gitlab/api/v4",
            ),
        ] {
            let credentials = credentials(instance, is_insecure).unwrap();
            assert_eq!(credentials.instance, address);
            assert_eq!(credentials.api.as_str(), api);
        }
        for bad in [
            "http://10.0.0.5:8080/gitlab",
            "gitlab.example.com",
            "https://gitlab.example.com/api/v4",
        ] {
            let error = credentials(Some(bad), false).unwrap_err();
            assert!(
                error
                    .to_string()
                    .starts_with(&format!("invalid GitLab instance URL: {bad}. "))
            );
        }
    }
}
