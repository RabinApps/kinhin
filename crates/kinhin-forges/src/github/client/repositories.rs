//! What the token can see: repositories, and files in them. Ported from `GitHubClient+ProjectFile.swift` and
//! `GitHubClient+Tree.swift`.

use kinhin_domain::ForgeId;
use percent_encoding::utf8_percent_encode;
use reqwest::Method;
use serde::de::DeserializeOwned;

use super::GitHubClient;
use crate::github::credentials::is_repository;
use crate::github::models::{PAGE_SIZE, Repository, Tree};
use crate::http::encoding::{PATH, QUERY_VALUE};
use crate::http::{Call, pagination};
use crate::repository::{PROJECT_FILE_MAX_BYTES, PROJECT_FILE_PATHS, read_limit};
use crate::{Error, RepoRef};

impl GitHubClient {
    /// The repositories the token can see, up to 2000, for the user to pick from: those of the scope's owner or, while
    /// there is no scope, all. Those that can run jobs come first.
    ///
    /// # Errors
    /// [`Error`] when GitHub does not list them.
    pub async fn list_repositories(&self) -> Result<Vec<RepoRef>, Error> {
        let credentials = &self.credentials;
        let path = if credentials.scope().is_empty() {
            "/user/repos?sort=full_name&affiliation=owner,collaborator,organization_member".to_owned()
        } else if credentials.repository().is_none() {
            format!("/orgs/{}/repos?type=all", credentials.scope())
        } else {
            format!("/users/{}/repos?sort=full_name", credentials.owner())
        };
        let found: Vec<Repository> = self.listed("repos", &path).await?;
        let mut found: Vec<_> = found
            .into_iter()
            .map(|repository| RepoRef {
                full_name: repository.full_name,
                is_private: repository.private.unwrap_or_default(),
                has_actions_enabled: repository.has_actions,
            })
            .collect();
        RepoRef::sort(&mut found);
        Ok(found)
    }

    /// The path of every file in `repository` at `git_ref` (`None`: the default branch). `None` when there are more
    /// than GitHub lists.
    ///
    /// # Errors
    /// [`Error`] when GitHub does not list them.
    pub async fn repository_paths(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<Option<Vec<String>>, Error> {
        let git_ref = utf8_percent_encode(git_ref.unwrap_or("HEAD"), QUERY_VALUE);
        let path = format!("/repos/{}/git/trees/{git_ref}?recursive=1", checked(repository)?);
        let Tree { tree, truncated } = self.get("git/trees", &path).await?;
        if truncated == Some(true) {
            return Ok(None);
        }
        let files = tree.into_iter().filter(|entry| entry.kind == "blob");
        Ok(Some(files.map(|entry| entry.path).collect()))
    }

    /// The file at `path` in `repository` at `git_ref` (`None`: the default branch), or `None` when there is none.
    ///
    /// # Errors
    /// [`Error::ProjectFileTooLarge`] when it is larger than `limit` bytes, and [`Error`] when it
    /// cannot be read.
    pub async fn repository_file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
        path: &str,
        limit: usize,
    ) -> Result<Option<Vec<u8>>, Error> {
        let path = utf8_percent_encode(path, PATH);
        let mut path = format!("/repos/{}/contents/{path}", checked(repository)?);
        if let Some(git_ref) = git_ref {
            path = format!("{path}?ref={}", utf8_percent_encode(git_ref, QUERY_VALUE));
        }
        // The file itself, instead of JSON with the file in it.
        let call = Call::new(Method::GET, self.url(&path), read_limit(limit));
        let call = call.accepting("application/vnd.github.raw+json");
        match self.transport.call(call).await {
            Ok(file) => Ok(Some(file.body)),
            Err(Error::NotFound { .. }) => Ok(None),
            Err(Error::TooLarge { .. }) => Err(Error::ProjectFileTooLarge { limit }),
            Err(error) => Err(error),
        }
    }

    /// The repository's own config file, wherever it is.
    pub(in crate::github) async fn project_file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<Option<Vec<u8>>, Error> {
        for path in PROJECT_FILE_PATHS {
            let file = self
                .repository_file(repository, git_ref, path, PROJECT_FILE_MAX_BYTES)
                .await?;
            if file.is_some() {
                return Ok(file);
            }
        }
        Ok(None)
    }

    /// All pages of a list that does not say how long it is. `path` has a query.
    pub(super) async fn listed<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<Vec<T>, Error> {
        let mut found = Vec::new();
        for page in pagination::PAGES {
            let batch: Vec<T> = self
                .get(what, &format!("{path}&per_page={PAGE_SIZE}&page={page}"))
                .await?;
            let is_last = batch.len() < PAGE_SIZE;
            found.extend(batch);
            if is_last {
                break;
            }
        }
        Ok(found)
    }
}

/// `repository`, when it is `owner/name` and cannot aim the request at another path.
pub(super) fn checked(repository: &str) -> Result<&str, Error> {
    if is_repository(repository) {
        Ok(repository)
    } else {
        Err(Error::InvalidRepository {
            forge: ForgeId::GitHub,
            repository: repository.to_owned(),
        })
    }
}
