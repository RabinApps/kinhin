//! The `kinhin-toolchain` command in every image: `kinhin-toolchain install node@22 pnpm` in a step installs what only
//! that job needs. It carries the same scripts as a bake, for each tool with and without a version.

use kinhin_domain::ToolchainsConfig;

use super::catalog::{Recipe, STACKS, TOOLS};
use super::script::{Privilege, VERSION, install};
use super::selection::Selection;
use crate::template::render;

const HELPER: &str = include_str!("../scripts/toolchains/helper.sh");
/// Stands for what a job names that the catalog does not know.
const SPEC: &str = "__KINHIN_SPEC__";
/// Ends each script inside the command.
const BODY: &str = "KINHIN_TOOLCHAIN_BODY";
/// Ends the command inside the script that writes it.
const COMMAND: &str = "KINHIN_TOOLCHAIN_COMMAND";

/// Something that a job can install.
struct Entry {
    id: &'static str,
    summary: &'static str,
    requires: Option<&'static str>,
    body: String,
    versioned: Option<String>,
    caches: Vec<&'static str>,
}

/// Puts the `kinhin-toolchain` command in an image, as root.
#[must_use]
pub fn helper_install_script() -> String {
    let command = toolchain_helper();
    format!(
        "# kinhin-toolchain: per-job installs (`kinhin-toolchain install node@22 pnpm`)\nmkdir -p /usr/local/bin\n\
         cat > /usr/local/bin/kinhin-toolchain <<'{COMMAND}'\n{command}{COMMAND}\n\
         chmod 755 /usr/local/bin/kinhin-toolchain"
    )
}

/// The `kinhin-toolchain` command itself.
#[must_use]
pub fn toolchain_helper() -> String {
    let entries = entries();
    let width = entries.iter().map(|entry| entry.id.len()).max().unwrap_or_default() + 2;
    let listing = lines(&entries, |entry| {
        let version = entry.versioned.as_ref().map_or("", |_| " [@version]");
        Some(format!("{:width$}{}{version}", entry.id, entry.summary))
    });
    let mut bodies = lines(&entries, |entry| {
        let plain = body(&format!("{}:0", entry.id), &entry.body);
        let versioned = entry.versioned.as_ref();
        let versioned = versioned.map(|text| body(&format!("{}:1", entry.id), text));
        Some(
            [Some(plain), versioned]
                .into_iter()
                .flatten()
                .collect::<Vec<_>>()
                .join("\n"),
        )
    });
    let (unknown, _) = script(&specs(SPEC));
    bodies.push('\n');
    bodies.push_str(&body("*:passthrough", &unknown));
    let known: Vec<String> = entries.iter().map(|entry| format!("'{}'", entry.id)).collect();
    let requirements = lines(&entries, |entry| {
        let requires = entry.requires?;
        Some(format!("  '{}') echo {requires} ;;", entry.id))
    });
    let cache_variables = lines(&entries, |entry| {
        let names = entry.caches.join(" ");
        (!names.is_empty()).then(|| format!("  '{}') echo {names} ;;", entry.id))
    });
    let values = [
        ("listing", listing.as_str()),
        ("bodies", &bodies),
        ("known", &known.join("|")),
        ("requirements", &requirements),
        ("cache_variables", &cache_variables),
    ];
    render(HELPER, &values)
}

/// Everything in the catalog that Linux has.
fn entries() -> Vec<Entry> {
    let tools = TOOLS.iter().map(|tool| {
        let (body, caches) = script(&specs(tool.id));
        let versioned = tool.has_version().then(|| script(&specs(&versioned(tool.id))).0);
        Entry {
            id: tool.id,
            summary: tool.summary,
            requires: tool.requires,
            body,
            versioned,
            caches,
        }
    });
    let stacks = STACKS
        .iter()
        .filter(|stack| !matches!(stack.recipe, Recipe::ReactNative));
    let stacks = stacks.map(|stack| {
        let (body, caches) = script(&stacks_of(stack.id));
        Entry {
            id: stack.id,
            summary: stack.summary,
            requires: stack.requires,
            body,
            versioned: Some(script(&stacks_of(&versioned(stack.id))).0),
            caches,
        }
    });
    tools.chain(stacks).collect()
}

/// The script for one entry, and the names of its caches.
fn script(toolchains: &ToolchainsConfig) -> (String, Vec<&'static str>) {
    let selection = Selection::new(toolchains);
    let caches = selection.caches.iter().map(|cache| cache.name).collect();
    (install(&selection, Privilege::Job), caches)
}

fn versioned(id: &str) -> String {
    format!("{id}@{VERSION}")
}

fn specs(spec: &str) -> ToolchainsConfig {
    ToolchainsConfig {
        specs: Some(vec![spec.to_owned()]),
        ..ToolchainsConfig::default()
    }
}

fn stacks_of(stack: &str) -> ToolchainsConfig {
    ToolchainsConfig {
        stacks: Some(vec![stack.to_owned()]),
        ..ToolchainsConfig::default()
    }
}

/// The case of the command that prints `script`.
fn body(pattern: &str, script: &str) -> String {
    format!("  '{pattern}')\n    cat <<'{BODY}'\n{script}\n{BODY}\n    ;;")
}

fn lines(entries: &[Entry], line: impl Fn(&Entry) -> Option<String>) -> String {
    entries.iter().filter_map(line).collect::<Vec<_>>().join("\n")
}
