//! `toolchains` alone: what the config says about projects, and all that can be installed. `ToolchainsCommand.run`

use kinhin_config::{Config, Project, Stack, Tool, ToolchainCache, catalog, stacks};
use kinhin_daemon::{SetupError, Workshop, megabytes, toolchain_summary};
use kinhin_domain::ToolchainsConfig;
use kinhin_schema::rpc::ToolchainsImage;
use serde::Serialize;

use super::images::used;
use crate::failure::Failure;
use crate::output::Output;

/// Where a macOS VM has the cache of its project.
const CACHE_ON_MACOS: &str = "/Volumes/My Shared Files/kinhin-cache";
/// The same in a Linux VM or container.
const CACHE_ON_LINUX: &str = "/var/kinhin-cache";

/// How to declare toolchains, and what else there is.
const HELP: &str = r#"Every project declares its own toolchains. In config.yaml:
  projects:
    - pattern: acme/api          # or acme/* for every repo of an owner
      repo_file: true            # read .kinhin/config.yml in the repo at each job's ref
    - pattern: acme/web
      toolchains:
        specs: ["node@22", "pnpm"]
        stacks: ["vercel"]

and in the repo's .kinhin/config.yml:
  toolchains:
    specs: ["go@1.22.5", "node@20"]

Propose them:    kinhin toolchains detect [PATH]
Check them:      kinhin toolchains inspect [--project acme/api]
Preview a repo:  kinhin toolchains --project acme/api [--ref main]
Bake it now:     kinhin image prepare --project acme/api [--ref main]

Running runners: kinhin toolchains add <id>... [--pool NAME] installs without a rebake.
Per job: every prepared Linux image also carries `kinhin-toolchain`, so a workflow step can install
only what it needs (`run: kinhin-toolchain install node@22 pnpm`). Inspect: kinhin toolchains helper --linux"#;

/// What `--json` prints. `ToolchainsCommand.jsonSummary`
#[derive(Serialize)]
struct Document<'a> {
    cache: Cache,
    images: Vec<Image<'a>>,
    projects: Vec<Entry<'a>>,
    stacks: Vec<Item<'a>>,
    tools: Vec<Item<'a>>,
}

#[derive(Serialize)]
struct Cache {
    auto_prune: bool,
    bytes: u64,
    guest_path_linux: &'static str,
    guest_path_macos: &'static str,
    max_age_days: i64,
    max_gb: i64,
    path: String,
}

#[derive(Serialize)]
struct Image<'a> {
    #[serde(skip_serializing_if = "Option::is_none")]
    last_used: Option<String>,
    name: &'a str,
    summary: &'a str,
}

#[derive(Serialize)]
struct Entry<'a> {
    brew: &'a [String],
    pattern: &'a str,
    repo_file: bool,
    share_cache: bool,
    specs: &'a [String],
    stacks: &'a [String],
}

#[derive(Serialize)]
struct Item<'a> {
    id: &'a str,
    #[serde(skip)]
    requires: Option<&'a str>,
    summary: &'a str,
}

impl<'a> Item<'a> {
    fn new(id: &'a str, requires: Option<&'a str>) -> Self {
        Self {
            id,
            requires,
            summary: toolchain_summary(id).unwrap_or_default(),
        }
    }

    fn line(&self) -> String {
        let requires = self.requires.map(|other| format!(" · requires: {other}"));
        format!("  {:14} {}{}", self.id, self.summary, requires.unwrap_or_default())
    }
}

impl<'a> From<&'a Project> for Entry<'a> {
    fn from(project: &'a Project) -> Self {
        let own = project.toolchains.as_ref();
        let list = |entries: fn(&ToolchainsConfig) -> &Option<Vec<String>>| {
            own.and_then(|own| entries(own).as_deref()).unwrap_or_default()
        };
        Self {
            brew: list(|own| &own.brew),
            pattern: &project.pattern,
            repo_file: project.repo_file,
            share_cache: project.share_cache,
            specs: list(|own| &own.specs),
            stacks: list(|own| &own.stacks),
        }
    }
}

impl Entry<'_> {
    fn lines(&self) -> Vec<String> {
        let mut lines = vec![format!("  {}", self.pattern)];
        if self.repo_file {
            lines.push("    versions:     from .kinhin/config.yml in the repo at each job's branch/tag".to_owned());
        }
        let brew = self.brew.iter().map(|name| format!("brew:{name}"));
        let stacks = self.stacks.iter().map(|name| format!("stack:{name}"));
        let own: Vec<_> = self.specs.iter().cloned().chain(brew).chain(stacks).collect();
        if !own.is_empty() {
            lines.push(format!("    toolchains:   {}", own.join(", ")));
        }
        let share = if self.share_cache { "yes" } else { "no" };
        lines.push(format!("    share_cache:  {share}"));
        lines
    }
}

pub(super) async fn run(workshop: &Workshop, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    // A config that is broken still leaves the catalog to show.
    let config = match workshop.config() {
        Ok(config) => Some(config),
        Err(SetupError::NoConfig(_)) => None,
        Err(error) => {
            output.warn(&error.to_string());
            None
        }
    };
    let cache = cache(workshop, config.as_ref()).await;
    let projects = config.iter().flat_map(|config| &config.projects);
    let projects: Vec<_> = projects.map(Entry::from).collect();
    let tools = catalog()
        .iter()
        .map(|tool: &Tool| Item::new(tool.id(), tool.requires()));
    let stacks = stacks()
        .iter()
        .map(|stack: &Stack| Item::new(stack.id(), stack.requires()));
    let (tools, stacks): (Vec<_>, Vec<_>) = (tools.collect(), stacks.collect());
    if is_json {
        let (images, _) = workshop.project_images().await;
        output.print_json(&Document {
            cache,
            images: images.iter().map(image).collect(),
            projects,
            stacks,
            tools,
        });
    } else {
        for line in text(&cache, &projects, &stacks, &tools) {
            output.print(&line);
        }
    }
    Ok(0)
}

async fn cache(workshop: &Workshop, config: Option<&Config>) -> Cache {
    let bounds = config.map(|config| config.toolchain_cache.clone()).unwrap_or_default();
    let ToolchainCache {
        auto_prune,
        max_age_days,
        max_gb,
    } = bounds;
    Cache {
        auto_prune,
        bytes: workshop.downloads_size().await,
        guest_path_linux: CACHE_ON_LINUX,
        guest_path_macos: CACHE_ON_MACOS,
        max_age_days,
        max_gb,
        path: workshop.toolchain_cache(config).display().to_string(),
    }
}

fn image(image: &ToolchainsImage) -> Image<'_> {
    Image {
        last_used: used(image),
        name: &image.name,
        summary: &image.contents,
    }
}

fn text(cache: &Cache, projects: &[Entry<'_>], stacks: &[Item<'_>], tools: &[Item<'_>]) -> Vec<String> {
    let mut lines = vec![
        "Toolchains (per project)".to_owned(),
        String::new(),
        "Projects (config.yaml `projects:` section)".to_owned(),
    ];
    if projects.is_empty() {
        lines.push("  none configured — every repo gets the plain base image (see below)".to_owned());
    }
    lines.extend(projects.iter().flat_map(Entry::lines));
    let (prune, days, gb) = (
        if cache.auto_prune { "on" } else { "off" },
        cache.max_age_days,
        cache.max_gb,
    );
    lines.push(format!(
        "  cache:        auto_prune: {prune}, max_age_days: {days}, max_gb: {gb}"
    ));
    lines.push(String::new());
    lines.push("Stacks (curated recipes — each installs only its own pieces)".to_owned());
    lines.extend(stacks.iter().map(Item::line));
    lines.push(String::new());
    lines.push("Tools (mise by default; a repo's .kinhin/config.yml may only name tools in this list)".to_owned());
    lines.extend(tools.iter().map(Item::line));
    lines.push(String::new());
    lines.push(format!("Shared cache: {} ({})", cache.path, megabytes(cache.bytes)));
    lines.push("Prune manually: kinhin toolchains prune [--dry-run]".to_owned());
    lines.push(String::new());
    lines.push(HELP.to_owned());
    lines
}
