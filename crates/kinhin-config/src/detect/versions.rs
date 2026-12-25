//! The files that pin versions: `.tool-versions`, `mise.toml` and those of single languages. `VersionFileProbe.swift`.

use super::ProjectFiles;
use super::hits::{Hits, Source, lines, said, shown, unquoted, without_comment};

const SINGLE: [(&str, &str); 9] = [
    (".nvmrc", "node"),
    (".node-version", "node"),
    (".python-version", "python"),
    (".ruby-version", "ruby"),
    (".go-version", "go"),
    (".swift-version", "swift"),
    (".terraform-version", "terraform"),
    (".bun-version", "bun"),
    (".java-version", "java"),
];

pub(super) fn look(files: &dyn ProjectFiles, hits: &mut Hits) {
    for (file, tool) in SINGLE {
        if let Some(text) = files.text(file) {
            pin(hits, file, tool, lines(&text).next().map(str::trim));
        }
    }
    let text = files.text(".tool-versions").unwrap_or_default();
    for line in text.lines() {
        let mut words = without_comment(line).split_whitespace();
        if let Some(tool) = words.next() {
            pin(hits, ".tool-versions", tool, words.next());
        }
    }
    for file in ["mise.toml", ".mise.toml"] {
        let text = files.text(file).unwrap_or_default();
        for (tool, version) in tools_of_mise(&text) {
            pin(hits, file, tool, version);
        }
    }
}

/// `file` names `tool`, in its own words.
fn pin(hits: &mut Hits, file: &str, tool: &str, version: Option<&str>) {
    let name = shown(tool);
    let reason = said(&format!("{file} pins {name}"), version, format!("{file} lists {name}"));
    hits.of(file, Source::Pin).tool(known_as(tool), version, reason);
}

/// The name that the catalog has for `tool`.
fn known_as(tool: &str) -> &str {
    match tool {
        "nodejs" => "node",
        "golang" => "go",
        "tofu" => "opentofu",
        _ => tool,
    }
}

/// The entries of `[tools]`: `node = "22"`, `node = ["22", "20"]`, `go = { version = "1.22" }`.
fn tools_of_mise(text: &str) -> Vec<(&str, Option<&str>)> {
    let (mut is_in_tools, mut tools) = (false, Vec::new());
    for line in text.lines().map(without_comment) {
        if line.starts_with('[') {
            is_in_tools = line == "[tools]";
        } else if let Some((key, value)) = line.split_once('=').filter(|_| is_in_tools) {
            let key = unquoted(key);
            if !key.is_empty() {
                tools.push((key, version_in(value)));
            }
        }
    }
    tools
}

/// The first text in quotes, in a table the one of its `version`. A value without quotes is one too.
fn version_in(value: &str) -> Option<&str> {
    let value = value.split_once("version").map_or(value, |(_, rest)| rest);
    let Some(open) = value.find(['"', '\'']) else {
        let is_list = value.trim().is_empty() || value.trim().starts_with(['{', '[']);
        return (!is_list).then_some(value.trim());
    };
    let (_, rest) = value.split_at(open);
    let quote = if rest.starts_with('"') { '"' } else { '\'' };
    rest.split(quote)
        .nth(1)
        .filter(|version| rest.matches(quote).count() > 1 && !version.is_empty())
}
