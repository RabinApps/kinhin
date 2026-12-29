//! The part of the config that has the image of a recipe made. `RecipeConfigEdit.swift`.

use std::path::Path;

use kinhin_config::{Config, Container, Docker, Edit, EntryList, Setting, Values, edit};
use kinhin_domain::{HostFacts, LinuxPlatform};
use kinhin_features::recipes::{Recipe, RecipeError, RecipeGuest, RecipeRuntime};

/// What the config of this machine needs for a recipe.
pub(super) struct Entry {
    /// For a message.
    pub(super) title: String,
    /// What to change, or `None` when the section is in use for something else.
    pub(super) edits: Option<Vec<Edit>>,
    /// Whether it is there and changes.
    pub(super) is_there: bool,
    pub(super) notes: Vec<String>,
    /// The arguments of the command that makes the image.
    pub(super) prepare: Vec<String>,
    /// The container image that it runs.
    pub(super) image: Option<String>,
    place: Place,
    /// The base that the config has afterwards.
    base: String,
    /// All of the entry, for a config without one.
    whole: Vec<Edit>,
}

enum Place {
    Tart(String),
    Pool(String),
    Container,
    Docker,
}

fn text(text: &str) -> Option<Setting> {
    Some(Setting::Text(text.to_owned()))
}

fn number(number: i64) -> Option<Setting> {
    Some(Setting::Number(number))
}

fn texts(words: &[&str]) -> Vec<String> {
    words.iter().map(|word| (*word).to_owned()).collect()
}

/// `values` with their keys in `section`.
fn below(section: &str, values: Values) -> Values {
    let named = values.into_iter();
    named.map(|(key, value)| (format!("{section}.{key}"), value)).collect()
}

/// How to have a section changed after all that runs one image: under the name which that has.
fn hint(image: &str) -> Option<String> {
    let name = image
        .strip_prefix("kinhin-")
        .filter(|name| kinhin_config::is_pool_name(name));
    name.map(|name| {
        format!("That section runs one image, {image}. To replace that image with this recipe, use --as {name}.")
    })
}

impl Entry {
    /// The entry `name` for `recipe`, whose script is in the file `script`.
    pub(super) fn new(
        recipe: &Recipe,
        name: &str,
        script: Option<&Path>,
        config: &Config,
        host: HostFacts,
    ) -> Result<Self, RecipeError> {
        let labels = Some(&recipe.labels).filter(|labels| !labels.is_empty());
        let make = Make {
            recipe,
            name,
            image: format!("kinhin-{name}"),
            values: vec![
                ("base_image".to_owned(), text(&recipe.base.pinned())),
                ("labels".to_owned(), labels.cloned().map(Setting::List)),
                (
                    "toolchains".to_owned(),
                    recipe.toolchains.clone().map(Setting::Toolchains),
                ),
                (
                    "provision_script".to_owned(),
                    script.and_then(|file| text(&file.to_string_lossy())),
                ),
            ],
        };
        match (recipe.runtime, &config.container) {
            (RecipeRuntime::Tart, _) => make.tart(config),
            (RecipeRuntime::Container, Some(container)) if !container.named_pools.is_empty() => {
                Ok(make.pool(container, host))
            }
            (RecipeRuntime::Container, container) => Ok(make.container(container.as_ref())),
            (RecipeRuntime::Docker, _) => Ok(make.docker(config.docker.as_ref())),
        }
    }

    /// The entry as it would stand in a config without one.
    pub(super) fn text(&self) -> String {
        // An edit needs something to add to.
        let start = "version: 1\n";
        let with_pools = "version: 1\ncontainer:\n  pools: {}\n";
        let stub = if matches!(self.place, Place::Pool(_)) {
            with_pools
        } else {
            start
        };
        let whole = edit(stub, &self.whole).unwrap_or_default();
        whole.strip_prefix(start).unwrap_or(&whole).trim_end().to_owned()
    }

    /// Whether `after` has this entry, and is the same as `before` in everything else.
    pub(super) fn is_all_that_changes(&self, before: &Config, after: &Config) -> bool {
        let is_right = self.base_in(after) == Some(self.base.as_str());
        is_right && self.without(before) == self.without(after)
    }

    fn base_in<'a>(&self, config: &'a Config) -> Option<&'a str> {
        let base = match &self.place {
            Place::Tart(name) => {
                let mut images = config.images.iter();
                images.find(|image| image.name == *name).map(|image| &image.base_image)
            }
            Place::Pool(name) => {
                let mut pools = config.container.iter().flat_map(|container| &container.named_pools);
                pools
                    .find(|pool| pool.name.as_ref() == Some(name))
                    .map(|pool| &pool.base_image)
            }
            Place::Container => config.container.as_ref().map(|container| &container.section.base_image),
            Place::Docker => config.docker.as_ref().map(|docker| &docker.base_image),
        };
        base?.as_deref()
    }

    fn without(&self, config: &Config) -> Config {
        let mut rest = config.clone();
        match &self.place {
            Place::Tart(name) => rest.images.retain(|image| image.name != *name),
            Place::Pool(name) => {
                if let Some(container) = &mut rest.container {
                    container.named_pools.retain(|pool| pool.name.as_ref() != Some(name));
                    // Where the section names none, it has the one of a pool.
                    container.section.image.clear();
                }
            }
            Place::Container => rest.container = None,
            Place::Docker => rest.docker = None,
        }
        rest
    }
}

struct Make<'a> {
    recipe: &'a Recipe,
    name: &'a str,
    /// The container image.
    image: String,
    /// What every kind of entry has.
    values: Values,
}

impl Make<'_> {
    fn tart(self, config: &Config) -> Result<Entry, RecipeError> {
        let name = self.name;
        // Two names that differ only in capitals are one folder on the disk of a Mac.
        if config.image.name.eq_ignore_ascii_case(name) {
            return Err(RecipeError::NotUsable(format!(
                "'{name}' is the name of your main Tart image, which kinhin doesn't replace. Pick another name with --as \
                 NAME"
            )));
        }
        let there = config.images.iter().find(|image| image.name.eq_ignore_ascii_case(name));
        if let Some(other) = there.filter(|image| image.name != name) {
            return Err(RecipeError::NotUsable(format!(
                "the config has an image called '{}'. Use exactly that name to replace it, or another one, with --as NAME",
                other.name
            )));
        }
        let scripts = &config.guest.tart;
        let (shared, key) = match self.recipe.guest {
            RecipeGuest::MacOs => (&scripts.macos_provision_script, "tart.macos.provision_script"),
            RecipeGuest::Linux => (&scripts.linux_provision_script, "tart.linux.provision_script"),
        };
        let note = (self.has_no_script() && shared.is_some()).then(|| {
            format!(
                "The recipe has no setup script, but your own {key} runs in every Tart image without one, so it will run \
                 in this one."
            )
        });
        // An entry that is replaced keeps what a recipe says nothing about: warm VMs, idle runners, updates.
        let (edit, add) = self.in_list(EntryList::Images, there.is_some(), self.values.clone(), Vec::new());
        Ok(Entry {
            title: format!("images: entry '{name}'"),
            edits: Some(vec![edit]),
            is_there: there.is_some(),
            notes: note.into_iter().collect(),
            prepare: texts(&["image", "prepare", "--image", name]),
            image: None,
            place: Place::Tart(name.to_owned()),
            base: self.recipe.base.pinned(),
            whole: vec![add],
        })
    }

    fn pool(self, container: &Container, host: HostFacts) -> Entry {
        let name = self.name;
        let there = container
            .named_pools
            .iter()
            .find(|pool| pool.name.as_deref() == Some(name));
        let mut values = self.values.clone();
        // Written out where the recipe leaves them out, or the pool would take those of the section.
        let platform = self.recipe.platform.unwrap_or_else(|| LinuxPlatform::native(host.arch));
        let toolchains = self.recipe.toolchains.clone().unwrap_or_default();
        values.retain(|(key, _)| key != "toolchains");
        values.extend([
            ("platform".to_owned(), text(platform.as_str())),
            ("docker".to_owned(), self.docker_inside()),
            ("toolchains".to_owned(), Some(Setting::Toolchains(toolchains))),
        ]);
        let first = vec![("image".to_owned(), text(&self.image))];
        let (edit, add) = self.in_list(EntryList::ContainerPools, there.is_some(), values, first);
        let note = (self.has_no_script() && container.section.provision_script.is_some()).then(|| {
            "The recipe has no setup script, but your own container.provision_script runs in every pool's image without \
             one, so it will run in this one."
                .to_owned()
        });
        Entry {
            title: format!("container pool '{name}'"),
            edits: Some(vec![edit]),
            is_there: there.is_some(),
            notes: note.into_iter().collect(),
            prepare: texts(&["image", "prepare", "--container", "--pool", name]),
            image: Some(there.map_or(self.image, |pool| pool.image.clone())),
            place: Place::Pool(name.to_owned()),
            base: self.recipe.base.pinned(),
            whole: vec![add],
        }
    }

    fn container(self, there: Option<&Container>) -> Entry {
        let mut values = self.values.clone();
        values.extend([self.platform(), ("docker".to_owned(), self.docker_inside())]);
        let size = there.map(|container| (container.section.cpus, container.section.memory_gb));
        let image = there.map(|container| container.section.image.clone());
        self.section(Place::Container, image, size, values)
    }

    fn docker(self, there: Option<&Docker>) -> Entry {
        let labels = &self.recipe.labels;
        let note = (!labels.is_empty()).then(|| {
            format!(
                "Docker runners take no labels of their own, so the recipe's are not used: {}",
                labels.join(", ")
            )
        });
        let mut values = self.values.clone();
        values.retain(|(key, _)| key != "labels");
        values.push(self.platform());
        let size = there.map(|docker| (docker.cpus, docker.memory_gb));
        let mut entry = self.section(Place::Docker, there.map(|docker| docker.image.clone()), size, values);
        entry.notes.extend(note);
        entry
    }

    /// A section that runs one image: `there`, if it is there. It has containers of this `size`. One that runs something
    /// else is left alone.
    fn section(self, place: Place, there: Option<String>, size: Option<(i64, i64)>, values: Values) -> Entry {
        let (section, option) = match place {
            Place::Docker => ("docker", "--docker"),
            _ => ("container", "--container"),
        };
        let is_ours = there.as_ref().is_none_or(|image| *image == self.image);
        let note = match &there {
            None => Some(format!(
                "The config has no {section}: section yet; adding one starts Linux runners in it."
            )),
            Some(image) if !is_ours => hint(image),
            Some(_) => None,
        };
        // This makes the section when there is none.
        let start = vec![
            ("enabled".to_owned(), Some(Setting::Flag(true))),
            ("image".to_owned(), text(&self.image)),
        ];
        let size = size.map(|(cpus, memory)| {
            [
                ("cpus".to_owned(), number(cpus)),
                ("memory_gb".to_owned(), number(memory)),
            ]
        });
        let new = start
            .into_iter()
            .chain(size.into_iter().flatten())
            .chain(values.clone());
        let whole = vec![Edit::Set(below(section, new.collect()))];
        let edits = if there.is_some() {
            vec![Edit::Set(below(section, values))]
        } else {
            whole.clone()
        };
        Entry {
            title: format!("{section}: section"),
            edits: is_ours.then_some(edits),
            is_there: there.is_some(),
            notes: note.into_iter().collect(),
            prepare: texts(&["image", "prepare", option, "--target", &self.image]),
            image: Some(self.image),
            place,
            base: self.recipe.base.pinned(),
            whole,
        }
    }

    /// What changes or adds the entry of `list`, and what adds it. A new one also has the values `first`.
    fn in_list(&self, list: EntryList, is_there: bool, values: Values, first: Values) -> (Edit, Edit) {
        let name = self.name.to_owned();
        let add = Edit::Add {
            list,
            name: name.clone(),
            values: first.into_iter().chain(values.clone()).collect(),
        };
        let change = if is_there {
            Edit::Update {
                list,
                name,
                new_name: None,
                values,
            }
        } else {
            add.clone()
        };
        (change, add)
    }

    /// Without one, a section has the platform of the machine.
    fn platform(&self) -> (String, Option<Setting>) {
        let platform = self.recipe.platform.map(LinuxPlatform::as_str);
        ("platform".to_owned(), platform.and_then(text))
    }

    fn docker_inside(&self) -> Option<Setting> {
        Some(Setting::Flag(self.recipe.docker_inside.unwrap_or_default()))
    }

    fn has_no_script(&self) -> bool {
        self.values
            .iter()
            .any(|(key, value)| key == "provision_script" && value.is_none())
    }
}
