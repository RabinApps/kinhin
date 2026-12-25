//! What the jobs of one repository find installed, and its image, for whoever asks at a terminal.
//! `ProjectImageService.swift`.

use kinhin_config::{Config, PROJECT_FILE_MAX_BYTES, PROJECT_FILE_PATHS, Project, read_project_file};
use kinhin_domain::{CategorizedError, ErrorCategory, ToolchainsConfig};
use kinhin_fleet::ImageSource as _;
use kinhin_images::{CacheOwner, ImageError, ProjectBake};
use tokio_util::sync::CancellationToken;

use super::inspect::is_name;
use super::plain;
use super::sources::{Source, covers};
use crate::{Images, RepositoryFile, SetupError, Workshop};

/// What the toolchains of a repository come to.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProjectToolchains {
    /// Who asks for them.
    pub origin: ToolchainsOrigin,
    /// Why the file of the repository does not count.
    pub warning: Option<String>,
    /// The image with them. `None` when there are none, so that jobs get the plain one.
    pub bake: Option<ProjectBake>,
}

/// Who asks for the toolchains of a repository.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ToolchainsOrigin {
    /// Its own file.
    RepositoryFile,
    /// The entry of `projects:` with this pattern.
    Project(String),
    /// Nobody.
    Nobody,
}

/// Why nobody can say what a repository gets.
#[derive(Debug, thiserror::Error)]
pub enum ProjectError {
    /// The config does not load.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// That is no name of a repository.
    #[error("--project must be owner/name, got '{0}'")]
    NoRepository(String),
    /// That is no name of a branch or tag.
    #[error("--ref must be the name of a branch or tag, got '{0}'")]
    NoRef(String),
    /// No entry is about it.
    #[error("no projects: entry matches '{0}' — add one (projects: [{{pattern: {0}, repo_file: true}}])")]
    NoEntry(String),
    /// No account is about it.
    #[error("no account covers '{0}': reading .kinhin/config.yml needs an accounts: entry for it")]
    NoAccount(String),
    /// The forge does not give the file away.
    #[error("could not read .kinhin/config.yml of {repository}: {why}")]
    Unread {
        /// The repository.
        repository: String,
        /// What each account met.
        why: String,
    },
}

impl CategorizedError for ProjectError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Setup(error) => error.category(),
            Self::Unread { .. } => ErrorCategory::Runtime,
            Self::NoRepository(_) | Self::NoRef(_) | Self::NoEntry(_) | Self::NoAccount(_) => ErrorCategory::Config,
        }
    }
}

/// What the file of a repository says.
#[derive(Default)]
struct Asked {
    toolchains: Option<ToolchainsConfig>,
    warning: Option<String>,
}

impl Workshop {
    /// What `repository` gets at the branch or tag `git_ref`, or at its default branch, as the engine decides it for a job.
    /// Only for an entry with `repo_file: true` a forge is asked.
    ///
    /// # Errors
    /// [`ProjectError`] when nobody can say.
    pub async fn project_toolchains(
        &self,
        repository: &str,
        git_ref: Option<&str>,
    ) -> Result<ProjectToolchains, ProjectError> {
        let mut parts = repository.split('/');
        let is_whole = repository.contains('/') && parts.all(|part| !part.is_empty() && part != "*");
        if !is_whole || !is_name(repository) {
            return Err(ProjectError::NoRepository(plain(repository)));
        }
        if let Some(git_ref) = git_ref.filter(|git_ref| !is_name(git_ref)) {
            return Err(ProjectError::NoRef(plain(git_ref)));
        }
        let config = self.config_of_projects().await?;
        let project = Project::of(&config.projects, repository);
        let project = project.ok_or_else(|| ProjectError::NoEntry(repository.to_owned()))?;
        let asked = if project.repo_file {
            self.asked_by(&config, repository, git_ref).await?
        } else {
            Asked::default()
        };
        let (origin, toolchains) = match (asked.toolchains, &project.toolchains) {
            (Some(toolchains), _) => (ToolchainsOrigin::RepositoryFile, Some(toolchains)),
            (None, Some(own)) => (ToolchainsOrigin::Project(project.pattern.clone()), Some(own.clone())),
            (None, None) => (ToolchainsOrigin::Nobody, None),
        };
        let cache = project.share_cache.then(|| owner(&config, repository));
        let bake = toolchains.map(|toolchains| ProjectBake {
            base: config.image.name.clone(),
            toolchains,
            cache,
        });
        Ok(ProjectToolchains {
            origin,
            warning: asked.warning,
            bake,
        })
    }

    /// What the file of `repository` says, as the first account that covers it reads it.
    async fn asked_by(&self, config: &Config, repository: &str, git_ref: Option<&str>) -> Result<Asked, ProjectError> {
        let sources = self.sources(config).await;
        let (mut is_covered, mut problems) = (false, Vec::new());
        for source in sources.iter().filter(|source| covers(&source.account, repository)) {
            is_covered = true;
            match self.own_file(source, repository, git_ref).await {
                Ok(asked) => return Ok(asked),
                Err(why) => problems.push(why),
            }
        }
        Err(if is_covered {
            ProjectError::Unread {
                repository: repository.to_owned(),
                why: problems.join("; "),
            }
        } else {
            ProjectError::NoAccount(repository.to_owned())
        })
    }

    /// The first file that is there counts, also when it is wrong.
    async fn own_file(&self, source: &Source, repository: &str, git_ref: Option<&str>) -> Result<Asked, String> {
        let reader = source.reader.as_ref().map_err(|why| source.problem(why))?;
        for path in PROJECT_FILE_PATHS {
            let file = reader.file(repository, git_ref, path, PROJECT_FILE_MAX_BYTES).await;
            let read = match file.map_err(|why| self.shown(&why))? {
                RepositoryFile::Missing => continue,
                RepositoryFile::TooLarge => Err(format!("{path} is larger than {PROJECT_FILE_MAX_BYTES} bytes")),
                RepositoryFile::Contents(contents) => read_project_file(&contents).map_err(|error| error.to_string()),
            };
            return Ok(match read {
                Ok(toolchains) => Asked {
                    toolchains,
                    warning: None,
                },
                Err(why) => Asked {
                    toolchains: None,
                    warning: Some(format!("{repository}: {} — repo file ignored", plain(&why))),
                },
            });
        }
        Ok(Asked::default())
    }
}

impl Images {
    /// Makes the image `bake`, unless Tart has it.
    ///
    /// # Errors
    /// Any [`ImageError`], also when this is no Mac.
    pub async fn prepare_project(&self, bake: &ProjectBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        if self.project_images(cancel).await?.contains(&bake.name()) {
            return Ok(());
        }
        self.bake_project(bake, cancel).await
    }
}

/// Whose cache the image of `repository` uses: its server is that of the account whose jobs it has.
fn owner(config: &Config, repository: &str) -> CacheOwner {
    let account = config.accounts.iter().find(|account| covers(account, repository));
    let server = account.map(|account| account.instance.as_deref().unwrap_or(account.forge.as_str()));
    // Without an account it has no jobs, so any name will do.
    CacheOwner::new(server.unwrap_or("github"), repository)
}
