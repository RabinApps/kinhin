//! What the token can see: projects and groups, and files. Ported from `GitLabClient+ProjectFile.swift` and
//! `GitLabClient+Tree.swift` too.

use reqwest::Method;

use super::{FORGE, GitLabClient, PAGE_SIZE, encoded};
use crate::gitlab::models::{Group, Project, TreeEntry};
use crate::http::{Call, pagination};
use crate::repository::{PROJECT_FILE_MAX_BYTES, PROJECT_FILE_PATHS, read_limit};
use crate::{Error, RepoRef};

impl GitLabClient {
    /// The projects and groups whose runners the token can manage, for the user to pick from: it has to be a Maintainer
    /// of a project and an Owner of a group.
    ///
    /// # Errors
    /// [`Error`] when the server does not list them.
    pub async fn list_repositories(&self) -> Result<Vec<RepoRef>, Error> {
        let projects = self.list_projects().await?;
        let groups: Vec<Group> = self.paged("groups", "/groups?min_access_level=50").await?;
        let paths = projects
            .into_iter()
            .chain(groups.into_iter().map(|group| group.full_path));
        let mut found: Vec<_> = paths
            .map(|full_name| RepoRef {
                full_name,
                is_private: false,
                has_actions_enabled: None,
            })
            .collect();
        RepoRef::sort(&mut found);
        Ok(found)
    }

    /// The projects among them, which have files.
    ///
    /// # Errors
    /// [`Error`] when the server does not list them.
    pub async fn list_projects(&self) -> Result<Vec<String>, Error> {
        let path = "/projects?membership=true&min_access_level=40&simple=true&order_by=last_activity_at";
        let projects: Vec<Project> = self.paged("projects", path).await?;
        Ok(projects.into_iter().map(|project| project.path).collect())
    }

    /// The path of every file in `repository` at `git_ref` (`None`: the default branch). `None` when there are more than
    /// kinhin reads.
    ///
    /// # Errors
    /// [`Error`] when the server does not list them.
    pub async fn repository_paths(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<Option<Vec<String>>, Error> {
        let project = checked(repository)?;
        let git_ref = encoded(git_ref.unwrap_or("HEAD"));
        let mut paths = Vec::new();
        for page in pagination::PAGES {
            let path = format!(
                "/projects/{project}/repository/tree?recursive=true&ref={git_ref}&per_page={PAGE_SIZE}&page={page}"
            );
            let entries: Vec<TreeEntry> = self.get("repository/tree", &path).await?;
            let is_last = entries.len() < PAGE_SIZE;
            let files = entries.into_iter().filter(|entry| entry.kind == "blob");
            paths.extend(files.map(|entry| entry.path));
            if is_last {
                return Ok(Some(paths));
            }
        }
        Ok(None)
    }

    /// The file at `path` in `repository` at `git_ref` (`None`: the default branch), or `None` when there is none.
    ///
    /// # Errors
    /// [`Error::ProjectFileTooLarge`] when it is larger than `limit` bytes, and [`Error`] when it cannot be read.
    pub async fn repository_file(
        &self,
        repository: &str,
        git_ref: Option<&str>,
        path: &str,
        limit: usize,
    ) -> Result<Option<Vec<u8>>, Error> {
        let url = self.url(&format!(
            "/projects/{}/repository/files/{}/raw?ref={}",
            checked(repository)?,
            encoded(path),
            // GitLab wants a ref.
            encoded(git_ref.unwrap_or("HEAD"))
        ));
        match self.send(Call::new(Method::GET, url, read_limit(limit))).await {
            Ok(file) => Ok(Some(file.body)),
            Err(Error::NotFound { .. }) => Ok(None),
            Err(Error::TooLarge { .. }) => Err(Error::ProjectFileTooLarge { limit }),
            Err(error) => Err(error),
        }
    }

    /// The repository's own config file, wherever it is.
    pub(in crate::gitlab) async fn project_file(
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
}

/// `repository` as a part of a path, when it cannot aim the request at another one.
fn checked(repository: &str) -> Result<String, Error> {
    if repository.is_empty() || repository == "." || repository.contains("..") {
        return Err(Error::InvalidRepository {
            forge: FORGE,
            repository: repository.to_owned(),
        });
    }
    Ok(encoded(repository))
}
