//! What the files of the repositories that `projects:` names say they need, next to what the config gives them.
//! `RepoInspector.swift`.
//!
//! Everything read here was written by whoever can push to such a repository. Only names of the catalog, versions and
//! short quotes come out of it, and how much is read has bounds: so many repositories and files, of so many bytes, in so
//! much time.

use std::collections::BTreeSet;
use std::time::Duration;

use futures_util::future::BoxFuture;
use futures_util::{FutureExt as _, StreamExt as _, stream};
use kinhin_config::{
    Config, Detection, MOST_FILE_BYTES, PROJECT_FILE_PATHS, Project, ProjectFiles as _, RepositoryFiles, detect,
    read_project_file,
};
use kinhin_domain::ToolchainsConfig;
use kinhin_schema::rpc::{
    ToolchainsFinding, ToolchainsInspectReply, ToolchainsInspectRequest, ToolchainsInspection, ToolchainsSet,
};
use tokio::time::{Instant, timeout_at};

use super::plain;
use super::sources::{Source, covers};
use crate::{Refusal, RepositoryFile, Workshop};

/// How many repositories one inspection reads. Each takes a request for every file.
const MOST: usize = 100;
/// How many of them at the same time.
const AT_ONCE: usize = 4;
/// How long all of it takes at most: less than the daemon has for an answer.
const LIMIT: Duration = Duration::from_secs(100);
/// The longest name of a repository, branch or tag.
const LONGEST: usize = 255;
const BROKEN: &str = "looking through its files broke down";
const ONE_BY_ONE: &str = "ask for this one by its name";

/// A repository to look at.
struct Target<'a> {
    name: String,
    project: &'a Project,
    /// Who can read it, or nobody and why.
    sources: Result<Vec<&'a Source>, String>,
}

/// What was read of a repository.
struct Read {
    account: String,
    detection: Detection,
    file: OwnFile,
}

/// The config file of a repository.
#[derive(Default)]
struct OwnFile {
    is_there: bool,
    toolchains: Option<ToolchainsConfig>,
    problem: Option<String>,
}

impl Workshop {
    /// Reads the repositories that `projects:` names on their forges, or only the one that is asked for, and says which
    /// tools their files need. One that cannot be read says why.
    ///
    /// # Errors
    /// When the config does not load, or has no entry for the one that is asked for.
    pub async fn inspect_toolchains(
        &self,
        asked: &ToolchainsInspectRequest,
    ) -> Result<ToolchainsInspectReply, Refusal> {
        let config = self.config_of_projects().await;
        let config = config.map_err(|error| Refusal::new(self.without_secrets(&error.to_string(), None)))?;
        let git_ref = asked.r#ref.as_deref();
        if git_ref.is_some_and(|name| !is_name(name)) {
            return Err(Refusal::new("that is no name of a branch or tag"));
        }
        let deadline = Instant::now() + LIMIT;
        let sources = self.sources(&config).await;
        let targets = match &asked.project {
            Some(name) => vec![one(&config, &sources, name)?],
            None => self.targets(&config, &sources, deadline).await,
        };
        let row = |(index, target)| self.inspected(target, index >= MOST, git_ref, deadline).boxed();
        let rows: Vec<BoxFuture<'_, _>> = targets.into_iter().enumerate().map(row).collect();
        let repos = stream::iter(rows).buffered(AT_ONCE).collect().await;
        Ok(ToolchainsInspectReply { repos })
    }

    /// Reads `target`, unless it is one too many.
    async fn inspected(
        &self,
        target: Target<'_>,
        is_too_many: bool,
        git_ref: Option<&str>,
        deadline: Instant,
    ) -> ToolchainsInspection {
        let read = match target.sources {
            Ok(_) if is_too_many => Err(format!("kinhin reads {MOST} repositories at once; {ONE_BY_ONE}")),
            Ok(sources) => {
                let read = timeout_at(deadline, self.read(&target.name, &sources, git_ref)).await;
                read.unwrap_or_else(|_| Err(format!("there was no time left to read it; {ONE_BY_ONE}")))
            }
            Err(why) => Err(why),
        };
        row(target.name, target.project, read)
    }

    /// The repositories that `projects:` names, in its order. Those of an `owner/*` are what the forges list.
    async fn targets<'a>(&self, config: &'a Config, sources: &'a [Source], deadline: Instant) -> Vec<Target<'a>> {
        let mut targets = Vec::new();
        for project in &config.projects {
            match project.pattern.strip_suffix("/*") {
                None => targets.push(target(project.pattern.clone(), project, sources)),
                Some(owner) => targets.extend(self.targets_of(owner, project, config, sources, deadline).await),
            }
        }
        targets
    }

    async fn targets_of<'a>(
        &self,
        owner: &str,
        project: &'a Project,
        config: &Config,
        sources: &'a [Source],
        deadline: Instant,
    ) -> Vec<Target<'a>> {
        let (mut seen, mut targets, mut problems) = (BTreeSet::new(), Vec::new(), Vec::new());
        for source in sources.iter().filter(|source| source.is_of(owner)) {
            match self.names(source, deadline).await {
                Ok(mut names) => {
                    names.sort_by_key(|name| name.to_lowercase());
                    let is_its = |name: &String| {
                        let entry = Project::of(&config.projects, name);
                        entry.is_some_and(|entry| entry.pattern == project.pattern) && covers(&source.account, name)
                    };
                    let names = names.into_iter().filter(|name| is_name(name) && is_its(name));
                    let new = names.filter(|name| seen.insert(name.to_lowercase()));
                    targets.extend(new.map(|name| Target {
                        name,
                        project,
                        sources: Ok(vec![source]),
                    }));
                }
                Err(why) => problems.push(source.problem(&why)),
            }
        }
        if targets.is_empty() {
            let why = if problems.is_empty() {
                "no account in config.yaml sees a repository of this owner".to_owned()
            } else {
                format!("could not list the repositories: {}", problems.join("; "))
            };
            targets.push(Target {
                name: project.pattern.clone(),
                project,
                sources: Err(why),
            });
        }
        targets
    }

    async fn names(&self, source: &Source, deadline: Instant) -> Result<Vec<String>, String> {
        let reader = source.reader.as_ref().map_err(Clone::clone)?;
        let names = timeout_at(deadline, reader.names()).await;
        let names = names.unwrap_or_else(|_| Err("the forge took too long".to_owned()));
        names.map_err(|why| self.shown(&why))
    }

    /// Reads `repository` with the first of `sources` that can.
    async fn read(&self, repository: &str, sources: &[&Source], git_ref: Option<&str>) -> Result<Read, String> {
        let mut problems = Vec::new();
        for source in sources {
            match self.files(source, repository, git_ref).await {
                Ok(files) => {
                    let account = source.account.name.to_string();
                    let look = move |_: &Self| Read {
                        account,
                        detection: detect(&files),
                        file: OwnFile::of(&files),
                    };
                    return self.away(look).await.or(Err(BROKEN.to_owned()));
                }
                Err(why) => problems.push(why),
            }
        }
        Err(problems.join("; "))
    }

    async fn files(&self, source: &Source, repository: &str, git_ref: Option<&str>) -> Result<RepositoryFiles, String> {
        let reader = source.reader.as_ref().map_err(|why| source.problem(why))?;
        let shown = |why: String| self.shown(&why);
        let paths = reader.paths(repository, git_ref).await.map_err(shown)?;
        let paths = paths.ok_or("it has more files than the forge lists")?;
        let mut files = RepositoryFiles::new(paths);
        for path in files.wanted() {
            let file = reader.file(repository, git_ref, &path, MOST_FILE_BYTES).await;
            if let RepositoryFile::Contents(contents) = file.map_err(shown)? {
                files.add(path, contents);
            }
        }
        Ok(files)
    }
}

/// The repository `name`, which an entry of `projects:` has to be about.
fn one<'a>(config: &'a Config, sources: &'a [Source], name: &str) -> Result<Target<'a>, Refusal> {
    let project = Project::of(&config.projects, name).filter(|_| is_name(name) && !name.ends_with("/*"));
    let project = project.ok_or_else(|| Refusal::new(no_entry(name)))?;
    Ok(target(name.to_owned(), project, sources))
}

/// Says that no entry of `projects:` is about the repository `name`.
pub(super) fn no_entry(name: &str) -> String {
    format!("{} is not selected by any projects: entry", plain(name))
}

fn target<'a>(name: String, project: &'a Project, sources: &'a [Source]) -> Target<'a> {
    let covering: Vec<_> = sources.iter().filter(|source| covers(&source.account, &name)).collect();
    let sources = if covering.is_empty() {
        Err("no account in config.yaml covers this repository".to_owned())
    } else {
        Ok(covering)
    };
    Target { name, project, sources }
}

/// Whether `name` can be that of a repository, branch or tag. It becomes a part of an address, where it is encoded.
pub(super) fn is_name(name: &str) -> bool {
    (1..=LONGEST).contains(&name.len()) && !name.chars().any(|c| c.is_control() || c.is_whitespace())
}

impl OwnFile {
    /// The first one that is there counts.
    fn of(files: &RepositoryFiles) -> Self {
        let Some(path) = PROJECT_FILE_PATHS.into_iter().find(|path| files.has(path)) else {
            return Self::default();
        };
        let read = match files.text(path) {
            Some(text) => read_project_file(text.as_bytes()).map_err(|error| error.to_string()),
            None => Err(format!("{path} is too large, or no text")),
        };
        let problem = read.as_ref().err().map(|why| plain(why));
        Self {
            is_there: true,
            toolchains: read.ok().flatten(),
            problem,
        }
    }
}

fn row(repository: String, project: &Project, read: Result<Read, String>) -> ToolchainsInspection {
    let (read, problem) = match read {
        Ok(read) => (Some(read), None),
        Err(why) => (None, Some(why)),
    };
    let account = read.as_ref().map(|read| read.account.clone());
    let (detection, file) = read.map(|read| (read.detection, read.file)).unwrap_or_default();
    // Without `repo_file: true` that file changes nothing.
    let (own, repo_file_problem) = if project.repo_file {
        (file.toolchains.as_ref(), file.problem)
    } else {
        (None, None)
    };
    let declared = set(own.or(project.toolchains.as_ref()));
    ToolchainsInspection {
        account,
        advice: detection.xcode.as_ref().map(kinhin_config::XcodeNeed::advice),
        has_repo_file: file.is_there,
        missing: missing(&detection, &declared),
        declared,
        findings: findings(&detection),
        pattern: project.pattern.clone(),
        problem,
        recommended_yaml: if detection.is_empty() {
            String::new()
        } else {
            detection.yaml()
        },
        recommended: ToolchainsSet {
            specs: detection.specs,
            stacks: detection.stacks,
        },
        repo_file_problem,
        repository,
        unmatched: detection.unmatched,
    }
}

fn set(toolchains: Option<&ToolchainsConfig>) -> ToolchainsSet {
    let list = |entries: Option<&Vec<String>>| entries.cloned().unwrap_or_default();
    ToolchainsSet {
        specs: list(toolchains.and_then(|all| all.specs.as_ref())),
        stacks: list(toolchains.and_then(|all| all.stacks.as_ref())),
    }
}

/// What the files need and `declared` does not have, in any version.
fn missing(detection: &Detection, declared: &ToolchainsSet) -> ToolchainsSet {
    let without = |wanted: &[String], there: &[String]| {
        let there: BTreeSet<_> = there.iter().map(|entry| tool_of(entry)).collect();
        let missing = wanted.iter().filter(|entry| !there.contains(&tool_of(entry)));
        missing.cloned().collect()
    };
    ToolchainsSet {
        specs: without(&detection.specs, &declared.specs),
        stacks: without(&detection.stacks, &declared.stacks),
    }
}

/// `node` of `node@20`.
fn tool_of(entry: &str) -> String {
    entry.split('@').next().unwrap_or_default().to_lowercase()
}

fn findings(detection: &Detection) -> Vec<ToolchainsFinding> {
    let findings = detection.evidence.iter().map(|finding| ToolchainsFinding {
        reason: finding.reason.clone(),
        source: finding.source.clone(),
        spec: finding.spec.clone(),
    });
    findings.collect()
}
