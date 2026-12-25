//! From what the files say to `specs:` and `stacks:`. `ToolchainNormalizer.swift`.

use std::collections::{BTreeMap, BTreeSet};

use super::hits::{Hit, Hits, shown};
use super::{Detection, Finding};
use crate::catalog::{Requirement, find_stack, find_tool};

/// How many reasons are kept, and names that the catalog does not know. A checkout can have any number of both.
const MOST: usize = 100;
/// The longest version. Those that exist are far shorter.
const LONGEST: usize = 64;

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
        Some((needs.flatten()?, *id))
    });
    // Nothing is installed that is not listed.
    let needs: Vec<(&str, &str)> = needs.map(|(needs, id)| (Requirement::id(needs), id)).collect();
    let mut implied = Vec::new();
    for (id, by) in needs {
        versions.entry((false, id)).or_insert_with(|| {
            implied.push((id, by));
            None
        });
    }
    let entries: BTreeMap<_, _> = versions
        .iter()
        .map(|(&(is_stack, id), version)| ((is_stack, id), entry(is_stack, id, version.as_deref())))
        .collect();
    let finding = |is_stack, id, source: &str, reason: &str| Finding {
        spec: entries.get(&(is_stack, id)).cloned().unwrap_or_default(),
        source: shown(source),
        reason: reason.to_owned(),
    };
    let found = known.iter();
    let found = found.map(|hit| finding(hit.is_stack, hit.id.as_str(), &hit.file, &hit.reason));
    let implied = implied.iter();
    let implied = implied.map(|(id, by)| finding(false, *id, "implied", &format!("required by {by}")));
    let mut evidence: Vec<_> = found.chain(implied).collect();
    evidence.sort_by(|one, other| (&one.spec, &one.source).cmp(&(&other.spec, &other.source)));
    // A workflow can run the same program in every step.
    evidence.dedup();
    evidence.truncate(MOST);
    let all = |stacks: bool| {
        let entries = entries.iter().filter(|((is_stack, _), _)| *is_stack == stacks);
        let mut entries: Vec<_> = entries.map(|(_, entry)| entry.clone()).collect();
        entries.sort();
        entries
    };
    let unknown: BTreeSet<String> = unknown.iter().map(|hit| shown(&hit.id)).collect();
    Detection {
        specs: all(false),
        stacks: all(true),
        evidence,
        unmatched: unknown.into_iter().take(MOST).collect(),
        xcode: None,
    }
}

/// What to write in the config for it.
fn entry(is_stack: bool, id: &str, version: Option<&str>) -> String {
    let tool = find_tool(id).filter(|_| !is_stack);
    let bare = || version.map_or_else(|| id.to_owned(), |version| format!("{id}@{version}"));
    tool.map_or_else(bare, |tool| tool.spec(version))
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
    (is_version && cleaned.len() <= LONGEST).then_some(cleaned)
}
