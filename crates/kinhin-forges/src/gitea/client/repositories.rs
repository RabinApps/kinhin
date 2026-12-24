//! What the token can see: repositories, and files in them.

use percent_encoding::utf8_percent_encode;
use reqwest::Method;
use serde::Deserialize;

use super::{FORGE, GiteaClient, PAGE_SIZE, QUERY_VALUE};
use crate::http::{MAX_RESPONSE_BYTES, pagination};
use crate::json::decode;
use crate::{Error, RepoRef};

/// Where a repository's own config file may be, in the order to look.
const PROJECT_FILE_PATHS: [&str; 2] = [".kinhin/config.yml", ".kinhin.yml"];
/// The most bytes such a file may have.
const PROJECT_FILE_MAX_BYTES: usize = 16 * 1024;
/// How much is read of it: enough more that whoever parses the file can say what is wrong with one just over the limit.
const FILE_READ_BYTES: usize = PROJECT_FILE_MAX_BYTES + 1024;

#[derive(Deserialize)]
struct RepositoryPage {
    data: Option<Vec<Repository>>,
}

#[derive(Deserialize)]
struct Repository {
    full_name: String,
    private: Option<bool>,
    has_actions: Option<bool>,
}

#[derive(Deserialize)]
struct Tree {
    tree: Vec<TreeEntry>,
    truncated: Option<bool>,
}

#[derive(Deserialize)]
struct TreeEntry {
    path: String,
    #[serde(rename = "type")]
    kind: String,
}

impl GiteaClient {
    /// The repositories the token can see, up to 1000, for the user to pick from. Those that can run jobs come first.
    ///
    /// # Errors
    /// [`Error`] when the server does not list them.
    pub async fn list_repositories(&self) -> Result<Vec<RepoRef>, Error> {
        let mut found = Vec::new();
        for page in pagination::PAGES {
            let query = format!("limit={PAGE_SIZE}&private=true&sorted=updated&page={page}");
            let body = self.get("/api/v1/repos/search", Some(&query)).await?;
            // Some releases answer a bare array.
            let wrapped = decode::<RepositoryPage>(FORGE, "repos/search", &body);
            let batch = match wrapped {
                Ok(RepositoryPage { data: Some(batch) }) => batch,
                _ => decode(FORGE, "repos/search", &body)?,
            };
            let is_last = batch.len() < PAGE_SIZE;
            found.extend(batch.into_iter().map(|repository| RepoRef {
                full_name: repository.full_name,
                is_private: repository.private.unwrap_or_default(),
                has_actions_enabled: repository.has_actions,
            }));
            if is_last {
                break;
            }
        }
        RepoRef::sort(&mut found);
        Ok(found)
    }

    /// The path of every file in `repository` at `git_ref` (`None`: the default branch). `None` when there are more than
    /// the server lists.
    ///
    /// # Errors
    /// [`Error`] when the server does not list them.
    pub async fn repository_paths(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<Option<Vec<String>>, Error> {
        let repository = checked(repository)?;
        let git_ref = utf8_percent_encode(git_ref.unwrap_or("HEAD"), QUERY_VALUE);
        let path = format!("/api/v1/repos/{repository}/git/trees/{git_ref}");
        let body = self
            .send(Method::GET, &path, Some("recursive=true"), MAX_RESPONSE_BYTES)
            .await?;
        let Tree { tree, truncated } = decode(FORGE, "git/trees", &body)?;
        if truncated == Some(true) {
            return Ok(None);
        }
        let files = tree.into_iter().filter(|entry| entry.kind == "blob");
        Ok(Some(files.map(|entry| entry.path).collect()))
    }

    /// The file at `path` in `repository` at `git_ref` (`None`: the default branch), or `None` when there is none.
    ///
    /// # Errors
    /// [`Error::ProjectFileTooLarge`] when it is larger than a config file may be, and [`Error`] when it cannot be read.
    pub async fn repository_file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
        path: &str,
    ) -> Result<Option<Vec<u8>>, Error> {
        let path = format!("/api/v1/repos/{}/raw/{path}", checked(repository)?);
        let query = git_ref.map(|git_ref| format!("ref={}", utf8_percent_encode(git_ref, QUERY_VALUE)));
        match self.send(Method::GET, &path, query.as_deref(), FILE_READ_BYTES).await {
            Ok(file) => Ok(Some(file)),
            Err(Error::NotFound { .. }) => Ok(None),
            Err(Error::TooLarge { .. }) => Err(Error::ProjectFileTooLarge {
                limit: PROJECT_FILE_MAX_BYTES,
            }),
            Err(error) => Err(error),
        }
    }

    /// The repository's own config file, wherever it is.
    pub(in crate::gitea) async fn project_file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<Option<Vec<u8>>, Error> {
        for path in PROJECT_FILE_PATHS {
            let file = self.repository_file(repository, git_ref, path).await?;
            if file.is_some() {
                return Ok(file);
            }
        }
        Ok(None)
    }
}

/// `repository`, when it is `owner/name` and cannot aim the request at another path.
fn checked(repository: &str) -> Result<&str, Error> {
    let is_plain = |part: &str| !["", ".", ".."].contains(&part) && !part.contains(['?', '#']);
    if repository.split('/').count() == 2 && repository.split('/').all(is_plain) {
        Ok(repository)
    } else {
        Err(Error::InvalidRepository {
            forge: FORGE,
            repository: repository.to_owned(),
        })
    }
}
