//! From what the files say to `specs:` and `stacks:`. `ToolchainNormalizer.swift`.

use std::collections::{BTreeMap, BTreeSet};

use super::Detection;
use super::hits::{Hit, Hits};
use crate::catalog::{Requirement, find_stack, find_tool};

/// What the catalog knows of `hits`, each once and with the best version, and the runtimes that these need.
pub(super) fn from(hits: Hits) -> Detection {
    let is_known = |hit: &Hit| {
        if hit.is_stack {
            find_stack(&hit.id).is_some()
        } else {
            find_tool(&hit.id).is_some()
        }
    };
    let (mut known, unknown): (Vec<_>, Vec<_>) = hits.0.into_iter().partition(is_known);
    // Those of one source stay in the order in which they were found.
    known.sort_by_key(|hit| hit.source);
    let mut versions: BTreeMap<(bool, &str), Option<String>> = BTreeMap::new();
    for hit in &known {
        let version = versions.entry((hit.is_stack, &hit.id)).or_default();
        *version = version.take().or_else(|| clean(hit.version.as_deref()?, &hit.id));
    }
    let needs = versions.keys().filter_map(|(is_stack, id)| {
        let needs = if *is_stack {
            find_stack(id).map(|stack| stack.requires)
        } else {
            find_tool(id).map(|tool| tool.requires)
        };
        needs.flatten()
    });
    // Nothing is installed that is not listed.
    let needs: Vec<&str> = needs.map(Requirement::id).collect();
    for id in needs {
        versions.entry((false, id)).or_default();
    }
    let (mut specs, mut stacks) = (Vec::new(), Vec::new());
    for ((is_stack, id), version) in &versions {
        if *is_stack {
            stacks.push(
                version
                    .as_ref()
                    .map_or((*id).to_owned(), |version| format!("{id}@{version}")),
            );
        } else {
            specs.extend(find_tool(id).map(|tool| tool.spec(version.as_deref())));
        }
    }
    specs.sort();
    stacks.sort();
    let unknown: BTreeSet<String> = unknown.into_iter().map(|hit| hit.id).collect();
    Detection {
        specs,
        stacks,
        unmatched: unknown.into_iter().collect(),
        xcode: None,
    }
}

/// `v22.1.0` is `22.1.0`. Of a range such as `^20.1`, `>=3.11,<4` or `20.x` the oldest version counts, without what is
/// too exact for one. `lts/*`, an expression or what is not safe in a script is none.
pub(super) fn clean(version: &str, tool: &str) -> Option<String> {
    let version = version.trim();
    let lowered = version.to_lowercase();
    if lowered.starts_with("lts") || ["latest", "*", "node"].contains(&lowered.as_str()) {
        return None;
    }
    let bare = version.trim_start_matches(['^', '~', '>', '=', '<', ' ']);
    let mut is_range = version.starts_with(['^', '~', '>', '=', '<']);
    let first = bare.split([' ', ',', '|']).next().unwrap_or_default();
    let first = first.strip_prefix(['v', 'V']).unwrap_or(first);
    let mut parts: Vec<&str> = first.split('.').filter(|part| !part.is_empty()).collect();
    while parts.last().is_some_and(|last| ["x", "X", "*"].contains(last)) {
        parts.pop();
        is_range = true;
    }
    // Java 8 is also called 1.8.
    if tool == "java" && parts.len() == 2 && parts.first() == Some(&"1") {
        parts.remove(0);
    }
    if tool == "flutter" {
        // It is the name of a tag, which only a whole version has.
        if parts.len() < 3 {
            return None;
        }
    } else if is_range {
        let has_major_versions = ["node", "java", "bun", "deno"].contains(&tool);
        parts.truncate(if has_major_versions { 1 } else { 2 });
    }
    let cleaned = parts.join(".");
    let is_safe = |letter: char| letter.is_ascii_alphanumeric() || "._-".contains(letter);
    let is_version = cleaned.starts_with(|first: char| first.is_ascii_alphanumeric()) && cleaned.chars().all(is_safe);
    is_version.then_some(cleaned)
}
