//! What a token can see: names for the user to pick a scope from, as the `listScopes` of Swift's `ForgeAdmin`s, and the
//! files of repositories, as `LiveRepoInspectionSource`.

use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::Account;
use kinhin_domain::{ForgeId, Secret};
use kinhin_forges::buildkite::{BuildkiteClient, BuildkiteCredentials};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaServer};
use kinhin_forges::github::{GitHubClient, GitHubCredentials};
use kinhin_forges::gitlab::{GitLabClient, GitLabCredentials};
use kinhin_forges::{Error, ForgeHttp, RepoRef, Services};

/// A file of a repository.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RepositoryFile {
    /// There is none.
    Missing,
    /// It has more bytes than were asked for.
    TooLarge,
    /// All that is in it.
    Contents(Vec<u8>),
}

/// Reads the repositories that the token of an account sees. An error is for people, and can repeat what the forge said.
#[async_trait]
pub trait Repositories: Send + Sync {
    /// Their names, whatever the scope of the account is.
    ///
    /// # Errors
    /// When the forge does not list them.
    async fn names(&self) -> Result<Vec<String>, String>;

    /// The path of every file in `repository` at `git_ref`, or on its default branch. `None` when there are too many.
    ///
    /// # Errors
    /// When the forge does not list them.
    async fn paths(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<String>>, String>;

    /// The file at `path`, if it has at most `limit` bytes.
    ///
    /// # Errors
    /// When the forge does not say.
    async fn file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
        path: &str,
        limit: usize,
    ) -> Result<RepositoryFile, String>;
}

/// The forges that list the files of a repository.
enum Reader {
    GitHub(GitHubClient),
    Gitea(GiteaClient),
    GitLab(GitLabClient),
}

impl Reader {
    /// Reaches the forge of `account`. `None` for one that kinhin cannot ask for files.
    fn new(services: Services, account: &Account, token: Secret<String>) -> Result<Option<Self>, Error> {
        let redactor = Arc::clone(&services.redactor);
        let http = ForgeHttp::new(services);
        let (address, is_http_allowed) = (account.instance.as_deref(), account.allow_insecure_http);
        // Without a scope, which would hide a part of what the token sees.
        let gitea = |server, http: Result<ForgeHttp, Error>, token| {
            let address = address.unwrap_or_default();
            let access = GiteaCredentials::new(server, token, "", address, is_http_allowed, &*redactor);
            let client = access.and_then(|access| http.and_then(|http| GiteaClient::new(http, access)));
            client.map(Self::Gitea)
        };
        let reader = match account.forge {
            ForgeId::Gitea => gitea(GiteaServer::Gitea, http, token),
            ForgeId::Forgejo => gitea(GiteaServer::Forgejo, http, token),
            ForgeId::GitHub => {
                let access = GitHubCredentials::new(token, "", address, is_http_allowed, &*redactor);
                let client = access.and_then(|access| http.and_then(|http| GitHubClient::new(http, access)));
                client.map(Self::GitHub)
            }
            ForgeId::GitLab => {
                let access = GitLabCredentials::new(token, "", address, is_http_allowed, &*redactor);
                let client = access.and_then(|access| http.and_then(|http| GitLabClient::new(http, access)));
                client.map(Self::GitLab)
            }
            ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket | ForgeId::KinhinRelay => return Ok(None),
        };
        reader.map(Some)
    }

    async fn scopes(&self) -> Result<Vec<RepoRef>, Error> {
        match self {
            Self::GitHub(client) => client.list_repositories().await,
            Self::Gitea(client) => client.list_repositories().await,
            Self::GitLab(client) => client.list_repositories().await,
        }
    }
}

#[async_trait]
impl Repositories for Reader {
    async fn names(&self) -> Result<Vec<String>, String> {
        let names = match self {
            // Its scopes have groups too.
            Self::GitLab(client) => client.list_projects().await,
            _ => self.scopes().await.map(names),
        };
        names.map_err(|error| error.to_string())
    }

    async fn paths(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<String>>, String> {
        let paths = match self {
            Self::GitHub(client) => client.repository_paths(repository, git_ref).await,
            Self::Gitea(client) => client.repository_paths(repository, git_ref).await,
            Self::GitLab(client) => client.repository_paths(repository, git_ref).await,
        };
        paths.map_err(|error| error.to_string())
    }

    async fn file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
        path: &str,
        limit: usize,
    ) -> Result<RepositoryFile, String> {
        let file = match self {
            Self::GitHub(client) => client.repository_file(repository, git_ref, path, limit).await,
            Self::Gitea(client) => client.repository_file(repository, git_ref, path, limit).await,
            Self::GitLab(client) => client.repository_file(repository, git_ref, path, limit).await,
        };
        match file {
            Ok(Some(contents)) => Ok(RepositoryFile::Contents(contents)),
            Ok(None) => Ok(RepositoryFile::Missing),
            Err(Error::ProjectFileTooLarge { .. }) => Ok(RepositoryFile::TooLarge),
            Err(error) => Err(error.to_string()),
        }
    }
}

fn names(found: Vec<RepoRef>) -> Vec<String> {
    found.into_iter().map(|repository| repository.full_name).collect()
}

/// Reads the repositories on the forge of `account` with `token`. `None` for a forge that kinhin cannot ask for files.
pub(super) fn reader(
    services: Services,
    account: &Account,
    token: Secret<String>,
) -> Result<Option<Arc<dyn Repositories>>, String> {
    let reader = Reader::new(services, account, token).map_err(|error| error.to_string())?;
    Ok(reader.map(|reader| -> Arc<dyn Repositories> { Arc::new(reader) }))
}

/// The names of what `token` can see on the forge of `account`, whatever the scope of that is. `None` for a forge that
/// cannot be asked. `buildkite` is where Buildkite is, for the tests: it has one address, which no config can change.
pub(super) async fn visible(
    services: Services,
    account: &Account,
    token: Secret<String>,
    buildkite: Option<&str>,
) -> Result<Option<Vec<String>>, Error> {
    if account.forge == ForgeId::Buildkite {
        let (access, http) = (
            BuildkiteCredentials::new(token, "", buildkite),
            ForgeHttp::new(services),
        );
        let client = access.and_then(|access| http.and_then(|http| BuildkiteClient::new(http, access)))?;
        return client.list_scopes().await.map(names).map(Some);
    }
    match Reader::new(services, account, token)? {
        Some(reader) => reader.scopes().await.map(names).map(Some),
        None => Ok(None),
    }
}

#[cfg(test)]
mod tests;
