//! What a `toolchains:` section installs. `ToolchainCatalog+Resolution.swift`, for Linux.

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use super::catalog::{self, FLUTTER_PACKAGES, Installer, Recipe, Stack, Tool};
use crate::container::CacheVariable;

/// The version that asks for whatever is newest.
pub(super) const LATEST: &str = "latest";
const FLUTTER_CHANNEL: &str = "stable";
const MISE_CACHE: CacheVariable = CacheVariable {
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
        let settings = |id: &str| {
            let settings = toolchains.releases.as_ref().and_then(|releases| releases.get(id));
            settings.cloned().unwrap_or_default()
        };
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
            Installer::Mise(newest) => {
                let spec = version.map_or_else(|| newest.to_owned(), |version| format!("{}@{version}", tool.id));
                add(&mut self.mise, spec);
            }
            Installer::Npm(package) => self.add_npm(package, version),
            Installer::Gem(gem) => {
                add(&mut self.gems, gem);
                // Gems need Ruby, and a compiler for what they build.
                for package in ["ruby", "ruby-dev", "build-essential"] {
                    add(&mut self.packages, package);
                }
            }
            Installer::Apt(package) => add(&mut self.packages, package),
            Installer::Release(repository) => {
                if !self.releases.iter().any(|release| release.id == tool.id) {
                    self.releases.push(Release {
                        id: tool.id,
                        version: version.unwrap_or(LATEST).to_owned(),
                        repository,
                        settings,
                    });
                }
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
            Recipe::MacOs => {
                add(&mut self.skipped, stack.id.to_owned());
                return;
            }
        }
        add(&mut self.checks, stack.check);
    }

    fn add_npm(&mut self, package: &str, version: Option<&str>) {
        let package = version.map_or_else(|| package.to_owned(), |version| format!("{package}@{version}"));
        add(&mut self.npm, package);
    }
}

/// Whether an entry names no version. A formula of Homebrew never does.
pub(super) fn is_unpinned(toolchains: &ToolchainsConfig) -> bool {
    let mut versioned = toolchains.specs.iter().chain(&toolchains.stacks).flatten();
    versioned.any(|entry| split(entry).1.is_none_or(|version| version == LATEST))
        || toolchains.brew.iter().any(|formulas| !formulas.is_empty())
}

/// `go@1.27` is `go` and `1.27`. An empty version is none.
fn split(spec: &str) -> (&str, Option<&str>) {
    let (id, version) = spec.split_once('@').unwrap_or((spec, ""));
    (id, Some(version).filter(|version| !version.is_empty()))
}

fn add<T: PartialEq>(list: &mut Vec<T>, item: T) {
    if !list.contains(&item) {
        list.push(item);
    }
}
