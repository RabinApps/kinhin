//! What an Azure DevOps organization is reached with.

use kinhin_domain::{ForgeCredentials, ForgeId, RedactedText, Redactor, Secret};
use reqwest::Url;

use crate::Error;
use crate::http::address::server_base;

/// A token, and the agent pool of an organization that it is used on.
#[derive(Clone, Debug)]
pub struct AzureDevOpsCredentials {
    pub(super) unified: ForgeCredentials,
    pub(super) base: Url,
}

impl AzureDevOpsCredentials {
    /// `scope` is the name of an agent pool, which may hold spaces. It is empty only while the user has yet to pick one:
    /// the client can then do nothing but list what there is. `instance` is the address of the organization
    /// (`https://dev.azure.com/acme`) or of a collection on a server of one's own. Plain http is only for this machine,
    /// unless `allow_insecure_http`: the token then travels readable.
    ///
    /// # Errors
    /// [`Error::InvalidAzureInstance`] when `instance` is no such address.
    pub fn new(
        token: Secret<String>,
        scope: impl Into<String>,
        instance: &str,
        allow_insecure_http: bool,
        redactor: &dyn Redactor,
    ) -> Result<Self, Error> {
        let is_base = |url: &Url| url.path().split('/').all(|part| part != "_apis");
        let Some(base) = server_base(instance, allow_insecure_http).filter(is_base) else {
            return Err(Error::InvalidAzureInstance(RedactedText::new(instance, redactor)));
        };
        Ok(Self {
            unified: ForgeCredentials {
                forge: ForgeId::AzureDevOps,
                token,
                scope: scope.into(),
                instance: Some(instance.to_owned()),
            },
            base,
        })
    }

    /// The name of the pool.
    pub(super) fn pool(&self) -> &str {
        self.unified.scope.trim()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct MaskToken;

    impl Redactor for MaskToken {
        fn redact(&self, text: &str) -> String {
            text.replace("pat", "[REDACTED]")
        }
    }

    fn credentials(instance: &str) -> Result<AzureDevOpsCredentials, Error> {
        let token = Secret::new("pat".to_owned());
        AzureDevOpsCredentials::new(token, " Mac Fleet ", instance, false, &MaskToken)
    }

    // AzureDevOpsClientTests.testInstanceScopeAndLabelValidation
    #[test]
    fn an_instance_is_an_organization_or_a_collection() {
        for (instance, base) in [
            ("https://dev.azure.com/acme", "https://dev.azure.com/acme"),
            (
                "https://tfs.example.com/tfs/DefaultCollection/",
                "https://tfs.example.com/tfs/DefaultCollection",
            ),
        ] {
            let credentials = credentials(instance).unwrap();
            assert_eq!(credentials.base.as_str(), base);
            assert_eq!(credentials.pool(), "Mac Fleet");
        }
        for bad in [
            "dev.azure.com/acme",
            "https://dev.azure.com/acme/_apis",
            "https://dev.azure.com/_apis/x",
            "http://tfs.example.com/tfs",
        ] {
            assert!(credentials(bad).is_err(), "{bad}");
        }
        let error = credentials("https://user:pat@dev.azure.com").unwrap_err().to_string();
        assert!(error.contains("https://user:[REDACTED]@dev.azure.com"), "{error}");
    }
}
