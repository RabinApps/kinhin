//! A repository's own config file, `.kinhin/config.yml`: the toolchains its jobs need.
//!
//! Anyone who can push to the repository writes it, and it decides what is installed on this host. So it may only name
//! tools and stacks from the catalog.

use kinhin_domain::ToolchainsConfig;

use crate::error::{ConfigError, Result};
use crate::text::is_word;
use crate::toolchains;
use crate::yaml::{self, Decode, Node, Path};
use crate::{catalog, written};

/// Where the file may be, in the order to look. The first one that is there counts.
pub const PROJECT_FILE_PATHS: [&str; 2] = [".kinhin/config.yml", ".kinhin.yml"];

/// The most bytes the file may have. Read one more than this to tell a longer file.
pub const PROJECT_FILE_MAX_BYTES: usize = 16 * 1024;

/// What errors call the file, as it has two names.
const LABEL: &str = ".kinhin config file";

/// The most nodes the file may have, where an alias counts as all it stands for.
const MAX_NODES: usize = 2000;
const MAX_DEPTH: usize = 16;

/// Reads the contents of a repository's config file: the toolchains it asks for, or `None` when it asks for none.
///
/// # Errors
/// [`ConfigError`] when it is no such file, or asks for something a repository may not decide.
pub fn read_project_file(contents: &[u8]) -> std::result::Result<Option<ToolchainsConfig>, ConfigError> {
    if contents.len() > PROJECT_FILE_MAX_BYTES {
        invalid!("{LABEL} is larger than {} KB", PROJECT_FILE_MAX_BYTES / 1024);
    }
    let Ok(text) = std::str::from_utf8(contents) else {
        invalid!("{LABEL} is not valid UTF-8");
    };
    let document = yaml::parse(text).map_err(|source| ConfigError::ProjectFileSyntax { source })?;
    let Some(document) = document else { return Ok(None) };
    // Few bytes of aliases can stand for billions of nodes.
    let mut nodes_left = MAX_NODES;
    if !fits(&document, MAX_DEPTH, &mut nodes_left) {
        invalid!("{LABEL} is too deeply nested or has too many entries (aliases count each use)");
    }
    let Some(written) = toolchains_of(&document)? else {
        return Ok(None);
    };
    let toolchains = toolchains::read(&written, false)?;
    let specs = toolchains.specs.as_deref().unwrap_or_default();
    for spec in specs {
        check_spec(spec)?;
    }
    let is_empty = specs.is_empty() && toolchains.stacks.as_deref().unwrap_or_default().is_empty();
    Ok((!is_empty).then_some(toolchains))
}

/// Whether `node` is at most `depth` deep and has at most `left` nodes, which are taken off. It stops at the first one
/// too many.
fn fits(node: &Node, depth: usize, left: &mut usize) -> bool {
    let Some(rest) = left.checked_sub(1) else { return false };
    *left = rest;
    let Some(below) = depth.checked_sub(1) else {
        return node.items().is_empty() && node.pairs().is_empty();
    };
    let items = node.items().iter().all(|item| fits(item, below, left));
    items
        && node
            .pairs()
            .iter()
            .all(|(key, value)| fits(key, below, left) && fits(value, below, left))
}

/// The `toolchains:` section of the file, which may have nothing else.
fn toolchains_of(document: &Node) -> Result<Option<written::Toolchains>> {
    let Node::Mapping(entries) = document else {
        invalid!("{LABEL} must be a mapping with a toolchains: section");
    };
    for (key, _) in entries {
        let name = key.text().unwrap_or("?");
        if name != "toolchains" {
            invalid!("{LABEL}: unsupported key '{name}' (only toolchains: is allowed)");
        }
    }
    let Some(section) = Node::find(entries, "toolchains") else {
        return Ok(None);
    };
    let Node::Mapping(entries) = section else {
        invalid!("{LABEL}: toolchains must be a mapping with specs: and/or stacks:");
    };
    for (key, _) in entries {
        let name = key.text().unwrap_or("?");
        if !matches!(name, "specs" | "stacks") {
            invalid!("{LABEL}: toolchains.{name} is not allowed in a repo file (only specs and stacks)");
        }
    }
    let written = written::Toolchains::decode(section, &Path::Key(&Path::Root, "toolchains"));
    let malformed = |error| ConfigError::Invalid(format!("{LABEL}: toolchains is malformed: {error}"));
    written.map(Some).map_err(malformed)
}

/// A tool has to be one of the catalog's, and its version nothing but a version: some installers would take an address
/// or another package there.
fn check_spec(spec: &str) -> Result<()> {
    let (id, version) = spec.split_once('@').unwrap_or((spec, "latest"));
    if catalog::find_tool(id).is_none() {
        invalid!("{LABEL}: '{id}' is not in the kinhin toolchain catalog (run `kinhin toolchains` to list it)");
    }
    let is_first = |c: char| c.is_ascii_alphanumeric();
    if !is_word(version, is_first, |c| is_first(c) || "._+-".contains(c)) {
        invalid!(
            "{LABEL}: '{spec}' has a version that is not allowed in a repo file (letters, digits and . _ + - only)"
        );
    }
    Ok(())
}
