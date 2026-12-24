//! What a token can see, for the user to pick a scope from. The `listScopes` of Swift's `ForgeAdmin`s.

use std::sync::Arc;

use kinhin_config::Account;
use kinhin_domain::{ForgeId, Secret};
use kinhin_forges::buildkite::{BuildkiteClient, BuildkiteCredentials};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaServer};
use kinhin_forges::github::{GitHubClient, GitHubCredentials};
use kinhin_forges::gitlab::{GitLabClient, GitLabCredentials};
use kinhin_forges::{Error, ForgeHttp, RepoRef, Services};

/// The names of what `token` can see on the forge of `account`, whatever the scope of that is. `None` for a forge that
/// cannot be asked. `buildkite` is where Buildkite is, for the tests: it has one address, which no config can change.
pub(super) async fn visible(
    services: Services,
    account: &Account,
    token: Secret<String>,
    buildkite: Option<&str>,
) -> Result<Option<Vec<String>>, Error> {
    let redactor = Arc::clone(&services.redactor);
    let http = ForgeHttp::new(services);
    let (address, is_http_allowed) = (account.instance.as_deref(), account.allow_insecure_http);
    let gitea = async |server, http: Result<ForgeHttp, Error>, token| {
        let address = address.unwrap_or_default();
        let access = GiteaCredentials::new(server, token, "", address, is_http_allowed, &*redactor);
        let client = access.and_then(|access| http.and_then(|http| GiteaClient::new(http, access)))?;
        client.list_repositories().await
    };
    let found: Vec<RepoRef> = match account.forge {
        ForgeId::Gitea => gitea(GiteaServer::Gitea, http, token).await,
        ForgeId::Forgejo => gitea(GiteaServer::Forgejo, http, token).await,
        ForgeId::GitHub => {
            let access = GitHubCredentials::new(token, "", address, is_http_allowed, &*redactor);
            let client = access.and_then(|access| http.and_then(|http| GitHubClient::new(http, access)))?;
            client.list_repositories().await
        }
        ForgeId::GitLab => {
            let access = GitLabCredentials::new(token, "", address, is_http_allowed, &*redactor);
            let client = access.and_then(|access| http.and_then(|http| GitLabClient::new(http, access)))?;
            client.list_repositories().await
        }
        ForgeId::Buildkite => {
            let access = BuildkiteCredentials::new(token, "", buildkite);
            let client = access.and_then(|access| http.and_then(|http| BuildkiteClient::new(http, access)))?;
            client.list_scopes().await
        }
        ForgeId::AzureDevOps | ForgeId::Bitbucket => return Ok(None),
    }?;
    Ok(Some(found.into_iter().map(|repository| repository.full_name).collect()))
}

#[cfg(test)]
mod tests;
