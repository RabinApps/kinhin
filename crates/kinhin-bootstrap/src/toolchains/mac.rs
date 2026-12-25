//! Installing toolchains in a VM with macOS. The macOS halves of `ToolchainCatalog+Resolution.swift` and
//! `RunnerBootstrap+Toolchains.swift`.
//!
//! Two things are not Swift's. A formula of an npm tool or a gem is installed, where Swift only checks it. And Flutter goes
//! into the image even without a shared cache: Swift leaves it out then, and its own check fails for want of it.

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use super::catalog::{self, Formula, Installer, Recipe, Stack, Tool};
use super::script;
use super::selection::{FLUTTER_CHANNEL, MISE_CACHE, Release, add, add_release, pinned, release_settings, split};
use crate::container::CacheVariable;
use crate::quote::shell_quote;
use crate::template::render;

const PATH: &str = include_str!("../scripts/toolchains/mac/path.sh");
const TAPS: &str = include_str!("../scripts/toolchains/mac/taps.sh");
const FORMULAS: &str = include_str!("../scripts/toolchains/mac/formulas.sh");
const GEMS: &str = include_str!("../scripts/toolchains/mac/gems.sh");
const FLUTTER: &str = include_str!("../scripts/toolchains/mac/flutter.sh");

const HOMEBREW_CACHE: CacheVariable = catalog::cache("HOMEBREW_CACHE", "brew");

/// Flutter comes with its version manager, whose formula is not Homebrew's own.
const FLUTTER_TAP: &str = "leoafarias/fvm";
const FLUTTER_FORMULAS: [Formula; 2] = ["fvm", "cocoapods"];
const FLUTTER_CHECK: &str = "fvm flutter --version && fvm list";
const REACT_NATIVE_FORMULAS: [Formula; 2] = ["watchman", "cocoapods"];
const REACT_NATIVE_JAVA: &str = "java@temurin-17";

/// Everything to install, each thing once and in the order of the config.
#[derive(Debug, Default)]
pub(super) struct Selection {
    taps: Vec<&'static str>,
    formulas: Vec<String>,
    mise: Vec<String>,
    npm: Vec<String>,
    gems: Vec<&'static str>,
    releases: Vec<Release>,
    /// The version of Flutter.
    flutter: Option<String>,
    /// Where the tools of the catalog keep what they download.
    tool_caches: Vec<CacheVariable>,
    checks: Vec<&'static str>,
}

impl Selection {
    pub(super) fn new(toolchains: &ToolchainsConfig) -> Self {
        let mut selection = Self::default();
        for spec in toolchains.specs.iter().flatten() {
            let (id, version) = split(spec);
            match catalog::find_tool(id) {
                Some(tool) => selection.add_tool(tool, version, release_settings(toolchains, id)),
                None => add(&mut selection.mise, spec.clone()),
            }
        }
        for formula in toolchains.brew.iter().flatten() {
            // `dotnet` is a tool of kinhin, and `dotnet-sdk` what Homebrew calls it.
            match catalog::find_tool(formula).or_else(|| catalog::find_formula(formula)) {
                Some(tool) => selection.add_tool(tool, None, release_settings(toolchains, tool.id)),
                None => add(&mut selection.formulas, formula.clone()),
            }
        }
        for name in toolchains.stacks.iter().flatten() {
            let (id, version) = split(name);
            if let Some(stack) = catalog::find_stack(id) {
                selection.add_stack(stack, version);
            }
        }
        selection
    }

    /// The caches of all of it. Swift has one for Flutter too, whose SDKs are then in the cache and not in the image, so a
    /// VM without the cache has no Flutter.
    pub(super) fn caches(&self) -> Vec<CacheVariable> {
        let mise = (!self.mise.is_empty()).then_some(MISE_CACHE);
        let homebrew = (!self.formulas.is_empty()).then_some(HOMEBREW_CACHE);
        mise.into_iter()
            .chain(homebrew)
            .chain(self.tool_caches.iter().copied())
            .collect()
    }

    /// What a user of Linux has of its own.
    pub(super) fn of_user(mise: Vec<String>, npm: Vec<String>) -> Self {
        Self {
            mise,
            npm,
            ..Self::default()
        }
    }

    /// The part that each runner user has of its own. Homebrew is only for the user that it belongs to.
    pub(super) fn for_runner_user(self) -> Self {
        Self {
            gems: self.gems,
            ..Self::of_user(self.mise, self.npm)
        }
    }

    /// Whether a runner user has nothing of this of its own.
    pub(super) fn is_empty(&self) -> bool {
        self.mise.is_empty() && self.npm.is_empty() && self.gems.is_empty()
    }

    fn add_tool(&mut self, tool: &'static Tool, version: Option<&str>, settings: ReleaseSettings) {
        match tool.installer {
            Installer::Mise(newest) => add(&mut self.mise, pinned(tool.id, newest, version)),
            // Homebrew has one version, so one that the config names is not looked at.
            Installer::MiseOrBrew(_, formula) | Installer::AptOrBrew(_, formula) => self.add_formulas(&[formula]),
            Installer::Npm(package) => add(&mut self.npm, pinned(package, package, version)),
            Installer::Gem(gem) => add(&mut self.gems, gem),
            Installer::Release(repository) => {
                add_release(&mut self.releases, Release::new(tool.id, version, repository, settings));
            }
        }
        for cache in tool.caches {
            add(&mut self.tool_caches, *cache);
        }
        add(&mut self.checks, tool.check);
    }

    fn add_stack(&mut self, stack: &'static Stack, version: Option<&str>) {
        let check = match stack.recipe {
            Recipe::Flutter => {
                add(&mut self.taps, FLUTTER_TAP);
                self.add_formulas(&FLUTTER_FORMULAS);
                self.flutter = Some(version.unwrap_or(FLUTTER_CHANNEL).to_owned());
                FLUTTER_CHECK
            }
            Recipe::ReactNative => {
                self.add_formulas(&REACT_NATIVE_FORMULAS);
                add(&mut self.mise, REACT_NATIVE_JAVA.to_owned());
                stack.check
            }
            Recipe::Npm(package) => {
                add(&mut self.npm, pinned(package, package, version));
                stack.check
            }
        };
        add(&mut self.checks, check);
    }

    fn add_formulas(&mut self, formulas: &[Formula]) {
        for formula in formulas {
            add(&mut self.formulas, (*formula).to_owned());
        }
    }
}

/// Installs `selection` and runs everything in it. The script goes over SSH, where no profile sets the `PATH`.
pub(super) fn install(selection: &Selection) -> String {
    let mut parts = vec!["set -euo pipefail".to_owned(), render(PATH, &[])];
    if !selection.taps.is_empty() {
        parts.push(render(TAPS, &[("taps", &script::words(&selection.taps))]));
    }
    if !selection.formulas.is_empty() {
        parts.push(render(FORMULAS, &[("formulas", &script::words(&selection.formulas))]));
    }
    parts.extend(script::mise(&selection.mise));
    if !selection.npm.is_empty() {
        parts.extend(script::npm(&selection.npm, ""));
        parts.push("# corepack: packageManager-field support (pnpm/yarn per project)".to_owned());
        parts.push("corepack enable 2>/dev/null || true".to_owned());
    }
    if !selection.gems.is_empty() {
        parts.push(render(GEMS, &[("gems", &script::words(&selection.gems))]));
    }
    if let Some(version) = &selection.flutter {
        parts.push(render(FLUTTER, &[("version", &shell_quote(version))]));
    }
    parts.extend(selection.releases.iter().map(script::release));
    if !selection.checks.is_empty() {
        parts.push("# Audit trail: verify every managed tool (output is logged)".to_owned());
        // `set -e` does not count a command before `&&` that fails.
        parts.push(format!("{} || exit 1", selection.checks.join(" && ")));
    }
    parts.join("\n\n")
}
