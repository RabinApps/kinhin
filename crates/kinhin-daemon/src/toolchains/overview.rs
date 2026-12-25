//! Which toolchains each entry of `projects:` has, the images with them, and what can be installed.

use std::cmp::Reverse;
use std::collections::BTreeMap;

use kinhin_config::{Config, Container, Project, Stack, Tool, ToolchainPlatform, catalog, stacks};
use kinhin_domain::{Redactor, RuntimeId};
use kinhin_fleet::ProjectBuild;
use kinhin_images::{CacheOwner, ProjectBake, ProjectImage, toolchain_summary};
use kinhin_schema::rpc::{
    self, ToolchainsBaseImage, ToolchainsCatalogEntry, ToolchainsImage, ToolchainsImageState, ToolchainsOverviewReply,
    ToolchainsProject, ToolchainsSource,
};
use tokio_util::sync::CancellationToken;

use super::plain;
use crate::{Images, Workshop};

/// An image for projects, and the repository that has it to itself, if one does.
struct Known {
    image: ToolchainsImage,
    owner: Option<CacheOwner>,
}

/// The images that Tart has, with their sizes in GB, or why nobody knows.
type OnDisk = Result<BTreeMap<String, Option<u64>>, String>;

impl Workshop {
    /// How toolchains resolve for each entry of `projects:`, the images there are and everything that can be installed.
    /// `builds` is what an engine knows about images that are not there. A config that does not load has no projects.
    pub async fn toolchains_overview(&self, builds: Vec<ProjectBuild>) -> ToolchainsOverviewReply {
        let images = self.images().await;
        let (images, problem) = match images {
            Ok(images) => (Some(images), None),
            Err(error) => (None, Some(self.without_secrets(&error.to_string(), None))),
        };
        let read = images.as_ref().and_then(|images| Some((images, images.config()?)));
        let Some((images, config)) = read else {
            return ToolchainsOverviewReply {
                base_images: Vec::new(),
                catalog: entries(),
                problem,
                project_images: false,
                repo_file_images: Vec::new(),
                repos: Vec::new(),
            };
        };
        let records = images.for_projects().await;
        let disk = if records.is_empty() {
            Ok(BTreeMap::new())
        } else {
            self.on_disk(images).await
        };
        let known = known(records, builds, &disk);
        let base_images = base_images(config);
        let base = base_of_jobs(config, &base_images);
        let mut repos: Vec<_> = config
            .projects
            .iter()
            .map(|project| row(config, project, &known))
            .collect();
        // Everything that no entry is about.
        repos.push(ToolchainsProject {
            base_image: None,
            brew: Vec::new(),
            images: Vec::new(),
            pattern: None,
            share_cache: false,
            source: ToolchainsSource::None,
            specs: Vec::new(),
            stacks: Vec::new(),
        });
        for repo in &mut repos {
            repo.base_image.clone_from(&base);
        }
        let is_claimed = |image: &Known| config.projects.iter().any(|project| serves(config, project, image));
        let others = known.iter().filter(|image| !is_claimed(image));
        ToolchainsOverviewReply {
            repo_file_images: others.map(|known| known.image.clone()).collect(),
            base_images,
            catalog: entries(),
            problem: None,
            project_images: config.uses_tart(),
            repos,
        }
    }

    /// The images that were made for projects, the one that was used last first, and why nobody knows which of them are
    /// still there, if so.
    pub async fn project_images(&self) -> (Vec<ToolchainsImage>, Option<String>) {
        let (images, broken) = match self.images().await {
            Ok(images) => (images, None),
            // Which images there are is no question for the config, only where Tart is.
            Err(error) => {
                let why = self.without_secrets(&error.to_string(), None);
                (self.images_for(None), Some(why))
            }
        };
        let records = images.for_projects().await;
        let disk = match broken {
            _ if records.is_empty() => return (Vec::new(), None),
            Some(why) => Err(why),
            None => self.on_disk(&images).await,
        };
        let made = records.into_iter().map(|record| made(record, &disk).image);
        let mut made: Vec<_> = made.collect();
        made.sort_by_key(|image| Reverse(image.last_used));
        (made, disk.err())
    }

    async fn on_disk(&self, images: &Images) -> OnDisk {
        let installed = images.installed(RuntimeId::Tart, &CancellationToken::new()).await;
        let installed = installed.map_err(|error| plain(&self.redactor.redact(&error.to_string())))?;
        Ok(installed.into_iter().map(|image| (image.name, image.size_gb)).collect())
    }
}

/// Every image for projects: those that the engine makes or could not make, then those that were made.
fn known(records: Vec<ProjectImage>, builds: Vec<ProjectBuild>, disk: &OnDisk) -> Vec<Known> {
    let mut known: Vec<_> = builds.into_iter().map(building).collect();
    for record in records {
        if known.iter().all(|build| build.image.name != record.name) {
            known.push(made(record, disk));
        }
    }
    known
}

fn building(build: ProjectBuild) -> Known {
    let ProjectBuild { bake, failure } = build;
    Known {
        image: ToolchainsImage {
            contents: bake.summary(),
            last_used: None,
            name: bake.name(),
            state: match failure {
                Some(_) => ToolchainsImageState::Failed,
                None => ToolchainsImageState::Building,
            },
            problem: failure.as_deref().map(plain),
            size_gb: None,
        },
        owner: bake.cache,
    }
}

fn made(record: ProjectImage, disk: &OnDisk) -> Known {
    let (state, size, problem) = match disk {
        Ok(sizes) => match sizes.get(&record.name) {
            Some(size) => (ToolchainsImageState::Ready, *size, None),
            None => (ToolchainsImageState::Missing, None, None),
        },
        Err(why) => (ToolchainsImageState::Unclear, None, Some(why.clone())),
    };
    Known {
        image: ToolchainsImage {
            contents: record.summary,
            last_used: Some(record.last_used_at.timestamp().into()),
            name: record.name,
            problem,
            size_gb: size.and_then(|size| i64::try_from(size).ok()),
            state,
        },
        owner: record.cache_owner,
    }
}

/// The entry `project`, without the image that its jobs start from.
fn row(config: &Config, project: &Project, known: &[Known]) -> ToolchainsProject {
    let own = project.toolchains.clone().unwrap_or_default();
    let mut images: Vec<_> = known.iter().filter(|image| serves(config, project, image)).collect();
    images.sort_by_key(|known| Reverse(known.image.last_used));
    let mut images: Vec<_> = images.into_iter().map(|known| known.image.clone()).collect();
    // With a cache each repository has an image of its own, whose name nobody knows before its first job.
    let wanted = bake(config, project, None).filter(|_| config.uses_tart() && !project.share_cache);
    if let (true, Some(bake)) = (images.is_empty(), wanted) {
        images.push(ToolchainsImage {
            contents: bake.summary(),
            last_used: None,
            name: bake.name(),
            problem: None,
            size_gb: None,
            state: ToolchainsImageState::Missing,
        });
    }
    ToolchainsProject {
        base_image: None,
        brew: own.brew.unwrap_or_default(),
        images,
        pattern: Some(project.pattern.clone()),
        share_cache: project.share_cache,
        source: if project.repo_file {
            ToolchainsSource::RepoFile
        } else if project.toolchains.is_some() {
            ToolchainsSource::Project
        } else {
            ToolchainsSource::None
        },
        specs: own.specs.unwrap_or_default(),
        stacks: own.stacks.unwrap_or_default(),
    }
}

/// The image with the `toolchains:` of `project`, if it has some.
fn bake(config: &Config, project: &Project, cache: Option<CacheOwner>) -> Option<ProjectBake> {
    Some(ProjectBake {
        base: config.image.name.clone(),
        toolchains: project.toolchains.clone()?,
        cache,
    })
}

/// Whether `known` has the `toolchains:` of `project` itself: for all of its repositories, or for one that the entry is
/// about. `ProjectToolchainsOverview.build`.
fn serves(config: &Config, project: &Project, known: &Known) -> bool {
    let is_its = |owner: &CacheOwner| {
        Project::of(&config.projects, &owner.name).is_some_and(|found| found.pattern == project.pattern)
    };
    known.owner.as_ref().is_none_or(is_its)
        && bake(config, project, known.owner.clone()).is_some_and(|bake| bake.name() == known.image.name)
}

/// What the runners of each runtime that takes jobs start from.
fn base_images(config: &Config) -> Vec<ToolchainsBaseImage> {
    let vms = config.uses_tart().then_some((RuntimeId::Tart, &config.image.name));
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    let container = config.container.iter().flat_map(Container::enabled_pools);
    let images = vms
        .into_iter()
        .chain(docker.map(|docker| (RuntimeId::Docker, &docker.image)))
        .chain(container.take(1).map(|pool| (RuntimeId::AppleContainer, &pool.image)));
    let on_the_wire = |(runtime, name): (RuntimeId, &String)| ToolchainsBaseImage {
        name: name.clone(),
        runtime: rpc::RuntimeId::from(runtime.as_str().to_owned()),
    };
    images.map(on_the_wire).collect()
}

/// The image of the jobs that no route is about: that of the default runtime.
fn base_of_jobs(config: &Config, images: &[ToolchainsBaseImage]) -> Option<String> {
    let usual = config.runtimes.as_ref().map(|runtimes| runtimes.default.as_str());
    let found = match usual {
        Some(usual) => images.iter().find(|image| image.runtime.as_str() == usual),
        None => images.first(),
    };
    found.map(|image| image.name.clone())
}

/// Everything that can be installed.
fn entries() -> Vec<ToolchainsCatalogEntry> {
    catalog().iter().map(tool).chain(stacks().iter().map(stack)).collect()
}

fn tool(tool: &Tool) -> ToolchainsCatalogEntry {
    let spec = tool.spec(None);
    // The newest needs no name.
    let version = spec.split_once('@').map(|(_, version)| version);
    let version = version.filter(|version| *version != "latest");
    ToolchainsCatalogEntry {
        category: tool.category().name().to_owned(),
        default_version: version.map(str::to_owned),
        id: tool.id().to_owned(),
        linux: true,
        macos: true,
        requires: tool.requires().into_iter().map(str::to_owned).collect(),
        spec: spec.clone(),
        summary: summary(tool.id()),
        takes_version: tool.takes_version(),
    }
}

fn stack(stack: &Stack) -> ToolchainsCatalogEntry {
    ToolchainsCatalogEntry {
        category: "stacks".to_owned(),
        default_version: stack.default_version().map(str::to_owned),
        id: stack.id().to_owned(),
        linux: stack.installs_on(ToolchainPlatform::Linux),
        macos: stack.installs_on(ToolchainPlatform::MacOs),
        requires: stack.requires().into_iter().map(str::to_owned).collect(),
        spec: stack.id().to_owned(),
        summary: summary(stack.id()),
        takes_version: stack.takes_version(),
    }
}

fn summary(id: &str) -> String {
    toolchain_summary(id).unwrap_or_default().to_owned()
}
