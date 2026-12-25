//! The image that tools are added to. `ToolchainAdd+Target.swift`.

use kinhin_config::{Config, Container, Docker, Edit, EntryList, Image, Setting, ToolchainPlatform, Values};
use kinhin_domain::ToolchainsConfig;
use kinhin_images::{RunningGuest, container_image_key, docker_image_key};

use super::AddError;

/// Which image it is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum Kind {
    /// The one in `image:`.
    DefaultImage,
    /// One of `images:`.
    Image,
    /// The one of `container:` without pools.
    ContainerSection,
    /// That of these pools, which all run it.
    ContainerPools(Vec<String>),
    /// The one of `docker:`.
    Docker,
}

/// The image that the tools go into.
#[derive(Clone, Debug)]
pub(crate) struct Target {
    pub(crate) kind: Kind,
    pub(crate) platform: ToolchainPlatform,
    /// What it is called in messages.
    pub(crate) title: String,
    /// The command that makes the image.
    pub(crate) prepare_command: String,
    /// The name of the image.
    pub(crate) image: String,
    /// What the config wants in it now.
    pub(crate) existing: ToolchainsConfig,
}

impl Target {
    /// What `pool` names in `config`, or without a name the image of the VMs.
    pub(crate) fn named(pool: Option<&str>, config: &Config) -> Result<Self, AddError> {
        let choices = || format!("the config has: {}", names(config).join(", "));
        let Some(pool) = pool else {
            return if config.uses_tart() {
                Ok(Self::default_image(&config.image))
            } else {
                let text = format!("Tart is not enabled: name a pool with --pool ({})", choices());
                Err(AddError::Usage(text))
            };
        };
        let images = config.images.iter().filter(|_| config.uses_tart());
        let default = Some(&config.image).filter(|image| config.uses_tart() && image.name == pool);
        let mut found: Vec<Self> = default.map(Self::default_image).into_iter().collect();
        found.extend(images.filter(|image| image.name == pool).map(Self::of_image));
        let container = config.container.as_ref();
        found.extend(container.and_then(|container| Self::of_container(pool, container)));
        let docker = config.docker.as_ref().filter(|_| pool == "docker");
        found.extend(docker.map(Self::of_docker));
        if found.len() > 1 {
            let titles: Vec<_> = found.into_iter().map(|target| target.title).collect();
            return Err(AddError::Usage(format!("'{pool}' names both {}", titles.join(" and "))));
        }
        let missing = || AddError::Usage(format!("no pool '{pool}': {}", choices()));
        found.pop().ok_or_else(missing)
    }

    fn default_image(image: &Image) -> Self {
        Self {
            kind: Kind::DefaultImage,
            prepare_command: "kinhin image prepare".to_owned(),
            ..Self::of_image(image)
        }
    }

    fn of_image(image: &Image) -> Self {
        let platform = if image.is_linux() {
            ToolchainPlatform::Linux
        } else {
            ToolchainPlatform::MacOs
        };
        Self {
            kind: Kind::Image,
            platform,
            title: format!("image {}", image.name),
            prepare_command: format!("kinhin image prepare --image {}", image.name),
            image: image.name.clone(),
            existing: image.toolchains.clone().unwrap_or_default(),
        }
    }

    fn of_container(name: &str, container: &Container) -> Option<Self> {
        let linux = |kind, title, prepare_command, pool: &kinhin_config::Pool| Self {
            kind,
            platform: ToolchainPlatform::Linux,
            title,
            prepare_command,
            image: pool.image.clone(),
            existing: pool.toolchains.clone().unwrap_or_default(),
        };
        let prepare = "kinhin image prepare --container";
        if container.named_pools.is_empty() {
            let title = "the container image".to_owned();
            let section = || linux(Kind::ContainerSection, title, prepare.to_owned(), &container.section);
            return (name == "container").then(section);
        }
        let mut pools = container.named_pools.iter();
        let pool = pools.find(|pool| pool.name.as_deref() == Some(name))?;
        let shared = container.pools_with(&pool.image).filter_map(|pool| pool.name.clone());
        let shared: Vec<String> = shared.collect();
        let plural = if shared.len() > 1 { "s" } else { "" };
        let title = format!("container pool{plural} {}", shared.join(", "));
        let prepare = format!("{prepare} --pool {name}");
        Some(linux(Kind::ContainerPools(shared), title, prepare, pool))
    }

    fn of_docker(docker: &Docker) -> Self {
        Self {
            kind: Kind::Docker,
            platform: ToolchainPlatform::Linux,
            title: "the Docker image".to_owned(),
            prepare_command: "kinhin image prepare --docker".to_owned(),
            image: docker.image.clone(),
            existing: docker.toolchains.clone().unwrap_or_default(),
        }
    }

    /// The key of the record of what is in the image.
    pub(crate) fn record_key(&self) -> String {
        match self.kind {
            Kind::DefaultImage | Kind::Image => self.image.clone(),
            Kind::ContainerSection | Kind::ContainerPools(_) => container_image_key(&self.image),
            Kind::Docker => docker_image_key(&self.image),
        }
    }

    /// What its instances are.
    pub(crate) fn guest(&self) -> RunningGuest {
        match (&self.kind, self.platform) {
            (Kind::DefaultImage | Kind::Image, ToolchainPlatform::MacOs) => RunningGuest::MacVm,
            (Kind::DefaultImage | Kind::Image, ToolchainPlatform::Linux) => RunningGuest::LinuxVm,
            (Kind::ContainerSection | Kind::ContainerPools(_) | Kind::Docker, _) => RunningGuest::Container,
        }
    }

    /// The edits after which the config wants `merged` in the image. None when it does already.
    pub(crate) fn edits(&self, merged: &ToolchainsConfig) -> Vec<Edit> {
        let lists = [
            ("specs", &self.existing.specs, &merged.specs),
            ("stacks", &self.existing.stacks, &merged.stacks),
        ];
        let changed = lists.into_iter().filter(|(_, old, new)| old != new);
        let changed: Vec<_> = changed
            .map(|(key, _, new)| (key, new.clone().map(Setting::List)))
            .collect();
        if changed.is_empty() {
            return Vec::new();
        }
        let values = |section: &str| -> Values {
            let values = changed.iter().cloned();
            let values = values.map(|(key, list)| (format!("{section}toolchains.{key}"), list));
            values.collect()
        };
        let update = |list, name: &str| Edit::Update {
            list,
            name: name.to_owned(),
            new_name: None,
            values: values(""),
        };
        match &self.kind {
            Kind::DefaultImage => vec![Edit::Set(values(""))],
            Kind::Image => vec![update(EntryList::Images, &self.image)],
            Kind::ContainerSection => vec![Edit::Set(values("container."))],
            Kind::Docker => vec![Edit::Set(values("docker."))],
            Kind::ContainerPools(names) => {
                // A pool's own toolchains replace those of the section, so it takes these along.
                let own = |pool: &String| Edit::OwnToolchains { pool: pool.clone() };
                let edits = names.iter();
                let edits = edits.flat_map(|name| [own(name), update(EntryList::ContainerPools, name)]);
                edits.collect()
            }
        }
    }
}

/// Everything that `--pool` can name.
fn names(config: &Config) -> Vec<&str> {
    let images = config.tart_images().filter(|_| config.uses_tart());
    let mut names: Vec<&str> = images.map(|image| image.name.as_str()).collect();
    if let Some(container) = &config.container {
        let pools = container.pools().iter();
        // Without named pools the section is the only one.
        names.extend(pools.map(|pool| pool.name.as_deref().unwrap_or("container")));
    }
    names.extend(config.docker.as_ref().map(|_| "docker"));
    names
}
