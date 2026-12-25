//! What a `toolchains:` section installs. `ToolchainCatalog+Resolution.swift`, for Linux.

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use super::catalog::{self, FLUTTER_PACKAGES, Installer, Recipe, Stack, Tool};
use crate::container::CacheVariable;

/// The version that asks for whatever is newest.
pub(super) const LATEST: &str = "latest";
/// What Flutter is installed from when no version is named.
pub(super) const FLUTTER_CHANNEL: &str = "stable";
pub(super) const MISE_CACHE: CacheVariable = CacheVariable {
    name: "MISE_CACHE_DIR",
    subdirectory: "mise",
};

/// A tool from its own releases.
#[derive(Debug)]
pub(super) struct Release {
    pub(super) id: &'static str,
    pub(super) version: String,
    pub(super) repository: &'static str,
    pub(super) settings: ReleaseSettings,
}

impl Release {
    pub(super) fn new(
        id: &'static str,
        version: Option<&str>,
        repository: &'static str,
        settings: ReleaseSettings,
    ) -> Self {
        Self {
            id,
            version: version.unwrap_or(LATEST).to_owned(),
            repository,
            settings,
        }
    }
}

/// Everything to install, each thing once and in the order of the config.
#[derive(Debug, Default)]
pub(super) struct Selection {
    pub(super) mise: Vec<String>,
    pub(super) npm: Vec<String>,
    pub(super) gems: Vec<&'static str>,
    pub(super) packages: Vec<&'static str>,
    pub(super) releases: Vec<Release>,
    /// The branch or tag of Flutter.
    pub(super) flutter: Option<String>,
    pub(super) caches: Vec<CacheVariable>,
    pub(super) checks: Vec<&'static str>,
    pub(super) skipped: Vec<String>,
}

impl Selection {
    pub(super) fn new(toolchains: &ToolchainsConfig) -> Self {
        let mut selection = Self::default();
        let settings = |id: &str| release_settings(toolchains, id);
        for spec in toolchains.specs.iter().flatten() {
            let (id, version) = split(spec);
            match catalog::find_tool(id) {
                Some(tool) => selection.add_tool(tool, version, settings(id)),
                None => add(&mut selection.mise, spec.clone()),
            }
        }
        // Homebrew is for macOS, but what the catalog knows has a way to Linux too.
        for formula in toolchains.brew.iter().flatten() {
            match catalog::find_tool(formula) {
                Some(tool) => selection.add_tool(tool, None, settings(formula)),
                None => add(&mut selection.skipped, formula.clone()),
            }
        }
        for name in toolchains.stacks.iter().flatten() {
            let (id, version) = split(name);
            if let Some(stack) = catalog::find_stack(id) {
                selection.add_stack(stack, version);
            }
        }
        if !selection.mise.is_empty() {
            selection.caches.insert(0, MISE_CACHE);
        }
        selection
    }

    fn add_tool(&mut self, tool: &'static Tool, version: Option<&str>, settings: ReleaseSettings) {
        match tool.installer {
            Installer::Mise(newest) | Installer::MiseOrBrew(newest, _) => {
                add(&mut self.mise, pinned(tool.id, newest, version));
            }
            Installer::Npm(package) => self.add_npm(package, version),
            Installer::Gem(gem) => {
                add(&mut self.gems, gem);
                // Gems need Ruby, and a compiler for what they build.
                for package in ["ruby", "ruby-dev", "build-essential"] {
                    add(&mut self.packages, package);
                }
            }
            Installer::AptOrBrew(package, _) => add(&mut self.packages, package),
            Installer::Release(repository) => {
                add_release(&mut self.releases, Release::new(tool.id, version, repository, settings));
            }
        }
        for package in tool.libraries {
            add(&mut self.packages, package);
        }
        for cache in tool.caches {
            add(&mut self.caches, *cache);
        }
        add(&mut self.checks, tool.check);
    }

    fn add_stack(&mut self, stack: &'static Stack, version: Option<&str>) {
        match stack.recipe {
            Recipe::Flutter => {
                for package in FLUTTER_PACKAGES {
                    add(&mut self.packages, package);
                }
                self.flutter = Some(version.unwrap_or(FLUTTER_CHANNEL).to_owned());
            }
            Recipe::Npm(package) => self.add_npm(package, version),
            Recipe::ReactNative => {
                add(&mut self.skipped, stack.id.to_owned());
                return;
            }
        }
        add(&mut self.checks, stack.check);
    }

    fn add_npm(&mut self, package: &str, version: Option<&str>) {
        add(&mut self.npm, pinned(package, package, version));
    }
}

/// What the config says about the releases of the tool `id`.
pub(super) fn release_settings(toolchains: &ToolchainsConfig, id: &str) -> ReleaseSettings {
    let settings = toolchains.releases.as_ref().and_then(|releases| releases.get(id));
    settings.cloned().unwrap_or_default()
}

/// Adds `release` unless there is one of that tool: the first that the config names counts.
pub(super) fn add_release(releases: &mut Vec<Release>, release: Release) {
    if !releases.iter().any(|known| known.id == release.id) {
        releases.push(release);
    }
}

/// `name` in this version, or what `newest` says without one.
pub(super) fn pinned(name: &str, newest: &str, version: Option<&str>) -> String {
    version.map_or_else(|| newest.to_owned(), |version| format!("{name}@{version}"))
}

/// Whether an entry names no version. A formula of Homebrew never does.
pub(super) fn is_unpinned(toolchains: &ToolchainsConfig) -> bool {
    let mut versioned = toolchains.specs.iter().chain(&toolchains.stacks).flatten();
    versioned.any(|entry| split(entry).1.is_none_or(|version| version == LATEST))
        || toolchains.brew.iter().any(|formulas| !formulas.is_empty())
}

/// `go@1.27` is `go` and `1.27`. An empty version is none.
pub(super) fn split(spec: &str) -> (&str, Option<&str>) {
    let (id, version) = spec.split_once('@').unwrap_or((spec, ""));
    (id, Some(version).filter(|version| !version.is_empty()))
}

pub(super) fn add<T: PartialEq>(list: &mut Vec<T>, item: T) {
    if !list.contains(&item) {
        list.push(item);
    }
}
