//! A recipe from the config of this machine and what its images were made from. `RecipeBuilder.swift` and
//! `RecipeExport.swift`.

use std::path::{Path, PathBuf};

use kinhin_config::{Config, Container, Image, Pool};
use kinhin_core::os::Os;
use kinhin_domain::{DockerPlatform, HostArch, InstanceNaming, LinuxPlatform, ToolchainsConfig};
use kinhin_images::{
    AppleBake, BakedImage, DockerBake, TartBake, TartBase, container_image_key, docker_image_key, read_script,
    toolchain_entries,
};
use reqwest::Url;

use super::{Recipe, RecipeBase, RecipeError, RecipeGuest, RecipeRuntime};
use crate::address::is_this_machine;

/// Which image of the config a recipe is made from.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RecipeSource {
    /// `image:` and the keys beside it.
    MainTart,
    /// The entry of `images:` with this name.
    Tart(String),
    /// `container:`, or one of its pools.
    Container {
        /// The name of the pool. Only with `container.pools`.
        pool: Option<String>,
    },
    /// `docker:`.
    Docker,
}

impl RecipeSource {
    /// The command that makes its `image`, for a message.
    #[must_use]
    pub fn command(&self, image: &str) -> String {
        let command = "kinhin image prepare";
        match self {
            Self::MainTart => command.to_owned(),
            Self::Tart(name) => format!("{command} --image {name}"),
            Self::Container { pool: None } => format!("{command} --container --target {image}"),
            Self::Container { pool: Some(name) } => format!("{command} --container --pool {name}"),
            Self::Docker => format!("{command} --docker --target {image}"),
        }
    }
}

/// Where the parts of a recipe come from.
#[derive(Clone, Copy)]
pub struct RecipeSources<'a> {
    /// The config.
    pub config: &'a Config,
    /// What each image was made from.
    pub baked: &'a [BakedImage],
    /// Reads the setup scripts.
    pub os: &'a dyn Os,
    /// The user's home folder, for a `~` in the path of a script.
    pub home: &'a Path,
    /// Tells the names that kinhin gives.
    pub naming: &'a InstanceNaming,
    /// The processor of this machine: its own platform is what every config gets that names none.
    pub arch: HostArch,
}

/// A recipe that was made from the config.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecipeDraft {
    /// The recipe.
    pub recipe: Recipe,
    /// What the person who saves it should know.
    pub notes: Vec<String>,
    /// Where its setup script is.
    pub script: Option<PathBuf>,
    /// The image that it describes.
    pub image: LocalImage,
}

/// The image of a recipe on this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LocalImage {
    /// Its name.
    pub name: String,
    /// What makes it.
    pub source: RecipeSource,
    /// Why it may not be what the recipe describes.
    pub doubt: Option<String>,
}

impl RecipeSources<'_> {
    /// The recipe of `source`. `guest` says what a Tart base runs whose name does not tell.
    ///
    /// # Errors
    /// When there is no such image in the config, or another machine could not make it.
    pub fn recipe(&self, source: &RecipeSource, guest: Option<RecipeGuest>) -> Result<RecipeDraft, RecipeError> {
        let mut draft = match source {
            RecipeSource::MainTart if self.config.tart_enabled => {
                self.tart(&self.config.image, guest, RecipeSource::MainTart)?
            }
            RecipeSource::MainTart => {
                let text = "the config has no Tart image. Name what to save with --container or --docker";
                return Err(not_buildable(text));
            }
            RecipeSource::Tart(name) => self.named_tart(name, guest)?,
            RecipeSource::Container { pool } => self.container(pool.as_deref())?,
            RecipeSource::Docker => self.docker()?,
        };
        let RecipeBase { digest, reference } = &draft.recipe.base;
        if digest.is_none() {
            // Only a Tart image is recorded with the version of its base.
            let first = if draft.recipe.runtime == RecipeRuntime::Tart {
                "Prepare the image first, or pin"
            } else {
                "Pin"
            };
            draft.notes.push(format!(
                "the exact version of {reference} isn't known, so another machine may get a newer one. {first} \
                 base_image to what `kinhin image digest {reference}` prints"
            ));
        }
        Ok(draft)
    }

    fn named_tart(&self, name: &str, guest: Option<RecipeGuest>) -> Result<RecipeDraft, RecipeError> {
        let main = self.config.tart_enabled.then_some(&self.config.image);
        if let Some(main) = main.filter(|main| main.name == name) {
            return self.tart(main, guest, RecipeSource::MainTart);
        }
        if let Some(image) = self.config.images.iter().find(|image| image.name == name) {
            return self.tart(image, guest, RecipeSource::Tart(name.to_owned()));
        }
        let names: Vec<_> = main
            .into_iter()
            .chain(&self.config.images)
            .map(|image| image.name.as_str())
            .collect();
        let known = if names.is_empty() {
            String::new()
        } else {
            format!(". It has: {}", names.join(", "))
        };
        Err(not_buildable(&format!(
            "the config has no Tart image named '{name}'{known}"
        )))
    }

    fn tart(
        &self,
        image: &Image,
        stated: Option<RecipeGuest>,
        source: RecipeSource,
    ) -> Result<RecipeDraft, RecipeError> {
        let TartBake {
            base,
            target,
            toolchains,
            provision_script,
            macos_provision_script,
            linux_provision_script,
            ..
        } = TartBake::new(image, &self.config.guest);
        // A name without a slash is another VM on this Mac.
        if !base.reference.contains('/') {
            return Err(not_published(&base.reference));
        }
        let published = self.published(&base.reference, base.digest.clone(), &target)?;
        let guest = guest_of(&base, stated)?;
        let shared = match guest {
            RecipeGuest::MacOs => macos_provision_script,
            RecipeGuest::Linux => linux_provision_script,
        };
        let script = self.script(provision_script.or(shared))?;
        self.draft(Parts {
            runtime: RecipeRuntime::Tart,
            guest,
            base: published,
            platform: None,
            labels: image.labels.as_ref(),
            toolchains,
            docker_inside: false,
            script,
            key: target.clone(),
            name: target,
            source,
            notes: Vec::new(),
        })
    }

    fn container(&self, name: Option<&str>) -> Result<RecipeDraft, RecipeError> {
        let container = self.config.container.as_ref();
        let container = container.ok_or_else(|| not_buildable("the config has no container: section"))?;
        let pool = pool_of(container, name)?;
        let AppleBake { linux, with_docker } = AppleBake::new(container, &pool.image, None);
        self.linux(
            linux,
            Linux {
                runtime: RecipeRuntime::Container,
                platform: pool.platform,
                labels: pool.labels.as_ref(),
                docker_inside: with_docker,
                has_base: pool.base_image.is_some(),
                key: container_image_key(&pool.image),
                source: RecipeSource::Container {
                    pool: name.map(str::to_owned),
                },
            },
        )
    }

    fn docker(&self) -> Result<RecipeDraft, RecipeError> {
        let docker = self.config.docker.as_ref();
        let docker = docker.ok_or_else(|| not_buildable("the config has no docker: section"))?;
        let DockerPlatform::Linux(platform) = docker.platform else {
            let text = "the docker: section runs Windows containers, and a recipe is only for Linux ones and macOS";
            return Err(not_buildable(text));
        };
        self.linux(
            DockerBake::new(docker, None),
            Linux {
                runtime: RecipeRuntime::Docker,
                platform,
                labels: None,
                docker_inside: false,
                has_base: docker.base_image.is_some(),
                key: docker_image_key(&docker.image),
                source: RecipeSource::Docker,
            },
        )
    }

    fn linux(&self, bake: DockerBake, about: Linux) -> Result<RecipeDraft, RecipeError> {
        let (reference, pin) = bake.base.reference.split_once('@').unzip();
        let reference = reference.unwrap_or(&bake.base.reference);
        let base = self.published(reference, pin.map(str::to_owned), &about.key)?;
        // `image:` may also name an image that was made elsewhere, which kinhin runs as it is. The config looks the same as
        // for one that kinhin makes from its usual base, so any name but one of kinhin's gets a warning.
        let own_name = bake.target.rsplit('/').next().unwrap_or_default();
        let is_foreign = !about.has_base && !own_name.starts_with("kinhin-");
        let warning = is_foreign.then(|| {
            format!(
                "the recipe starts from kinhin's default base, because the config sets no base_image. If you built {} \
                 yourself, what you put in it is not in the recipe",
                bake.target
            )
        });
        self.draft(Parts {
            runtime: about.runtime,
            guest: RecipeGuest::Linux,
            base,
            // The one that this machine has anyway is left out, so that another machine takes its own.
            platform: Some(about.platform).filter(|platform| platform.is_emulated(self.arch)),
            labels: about.labels,
            toolchains: bake.toolchains,
            docker_inside: about.docker_inside,
            script: self.script(bake.provision_script)?,
            key: about.key,
            name: bake.target,
            source: about.source,
            notes: warning.into_iter().collect(),
        })
    }

    fn draft(&self, parts: Parts) -> Result<RecipeDraft, RecipeError> {
        let toolchains = parts.toolchains.filter(|tools| !toolchain_entries(tools).is_empty());
        let wanted = toolchains.as_ref().map(toolchain_entries).unwrap_or_default();
        let made = self.record(&parts.key);
        let is_other = made.is_some_and(|made| made.toolchains.as_deref().unwrap_or_default() != wanted);
        let doubt = is_other.then(|| {
            format!(
                "{} was built with other toolchains than the config lists now, so it isn't what the recipe describes. \
                 Build it again with: {}",
                parts.name,
                parts.source.command(&parts.name)
            )
        });
        let (script, text) = parts.script.unzip();
        Ok(RecipeDraft {
            recipe: Recipe {
                runtime: parts.runtime,
                guest: parts.guest,
                base: parts.base,
                platform: parts.platform,
                labels: parts.labels.cloned().unwrap_or_default(),
                toolchains,
                docker_inside: parts.docker_inside.then_some(true),
                provision_script: text,
            },
            notes: parts.notes,
            script,
            image: LocalImage {
                name: parts.name,
                source: parts.source,
                doubt,
            },
        })
    }

    /// `reference` as a base that another machine can pull: with the version it is pinned to, else with the one that the
    /// image with this `key` was made from, if that was the same base.
    fn published(&self, reference: &str, pin: Option<String>, key: &str) -> Result<RecipeBase, RecipeError> {
        if self.is_local(reference) {
            return Err(not_published(reference));
        }
        let made = self.record(key).filter(|made| made.source == reference);
        Ok(RecipeBase {
            reference: reference.to_owned(),
            digest: pin.or_else(|| made?.digests.first().cloned()),
        })
    }

    /// Whether only this machine can find it: in a registry on it, or among the images that kinhin made.
    fn is_local(&self, reference: &str) -> bool {
        let Some((host, _)) = reference.split_once('/') else {
            return self.naming.is_ours(reference);
        };
        Url::parse(&format!("http://{host}")).is_ok_and(|url| is_this_machine(&url))
    }

    fn record(&self, key: &str) -> Option<&BakedImage> {
        self.baked.iter().find(|made| made.image == key)
    }

    fn script(&self, path: Option<String>) -> Result<Option<(PathBuf, String)>, RecipeError> {
        let Some(path) = path else { return Ok(None) };
        let (path, bytes) =
            read_script(self.os, &path, self.home).map_err(|error| not_buildable(&error.to_string()))?;
        let text = String::from_utf8(bytes);
        let text = text.map_err(|_| not_buildable(&format!("the setup script at {} isn't text", path.display())))?;
        Ok(Some((path, text)))
    }
}

/// What an image of Linux containers has besides its bake.
struct Linux<'a> {
    runtime: RecipeRuntime,
    platform: LinuxPlatform,
    labels: Option<&'a Vec<String>>,
    docker_inside: bool,
    /// Whether the config names a base.
    has_base: bool,
    key: String,
    source: RecipeSource,
}

/// All that a recipe and its image are put together from.
struct Parts<'a> {
    runtime: RecipeRuntime,
    guest: RecipeGuest,
    base: RecipeBase,
    platform: Option<LinuxPlatform>,
    labels: Option<&'a Vec<String>>,
    toolchains: Option<ToolchainsConfig>,
    docker_inside: bool,
    script: Option<(PathBuf, String)>,
    /// The key of the image in the records.
    key: String,
    name: String,
    source: RecipeSource,
    notes: Vec<String>,
}

/// The pool `name`, or the section itself when it has no pools.
fn pool_of<'a>(container: &'a Container, name: Option<&str>) -> Result<&'a Pool, RecipeError> {
    let pools = &container.named_pools;
    let names = || {
        let names: Vec<_> = pools.iter().filter_map(|pool| pool.name.as_deref()).collect();
        names.join(", ")
    };
    let Some(name) = name else {
        return if pools.is_empty() {
            Ok(&container.section)
        } else {
            let text = format!("the config has container pools. Pick one with --pool: {}", names());
            Err(not_buildable(&text))
        };
    };
    let pool = pools.iter().find(|pool| pool.name.as_deref() == Some(name));
    pool.ok_or_else(|| {
        not_buildable(&if pools.is_empty() {
            "the config has no container pools, so leave --pool out".to_owned()
        } else {
            format!("the config has no container pool named '{name}'. It has: {}", names())
        })
    })
}

/// The system in a Tart base. It decides which script applies, so it is asked for and never guessed.
fn guest_of(base: &TartBase, stated: Option<RecipeGuest>) -> Result<RecipeGuest, RecipeError> {
    let reference = &base.reference;
    let is_macos = reference.to_lowercase().contains("macos");
    let known = match base.system() {
        Some(system) if system == RecipeGuest::Linux.os() => Some(RecipeGuest::Linux),
        _ => is_macos.then_some(RecipeGuest::MacOs),
    };
    match (known, stated) {
        (Some(known), Some(stated)) if known != stated => {
            let system = if known == RecipeGuest::MacOs { "macOS" } else { "Linux" };
            Err(not_buildable(&format!(
                "{reference} runs {system}, which --guest contradicts"
            )))
        }
        (known, stated) => known.or(stated).ok_or_else(|| {
            not_buildable(&format!(
                "kinhin can't tell which system {reference} runs. Say so with --guest macos or --guest linux"
            ))
        }),
    }
}

fn not_buildable(text: &str) -> RecipeError {
    RecipeError::NotBuildable(text.to_owned())
}

fn not_published(name: &str) -> RecipeError {
    let usual = TartBase::configured(None).reference;
    not_buildable(&format!(
        "the base image '{name}' exists only on this machine, so another one couldn't build from it. Set base_image to a \
         published image, such as {usual}, or push yours to a registry first"
    ))
}
