//! GitHub workflows: the actions that set tools up, and well-known programs that their steps run. `WorkflowProbe.swift`.

use super::ProjectFiles;
use super::builds::child;
use super::hits::{FileHits, Hits, Source};
use crate::yaml::{Node, parse};

/// The folder of the workflows.
const FOLDER: &str = ".github/workflows";
/// How many steps of a file are looked at. Aliases can make a small file say more than anyone can read.
const MOST_STEPS: usize = 5_000;

/// An action, the tool it sets up, and the input with the version.
const ACTIONS: [(&str, &str, Option<&str>); 15] = [
    ("actions/setup-node", "node", Some("node-version")),
    ("actions/setup-go", "go", Some("go-version")),
    ("actions/setup-python", "python", Some("python-version")),
    ("actions/setup-java", "java", Some("java-version")),
    ("actions/setup-dotnet", "dotnet", None),
    ("ruby/setup-ruby", "ruby", Some("ruby-version")),
    (RUST, "rust", Some("toolchain")),
    ("hashicorp/setup-terraform", "terraform", Some("terraform_version")),
    ("pnpm/action-setup", "pnpm", Some("version")),
    ("oven-sh/setup-bun", "bun", Some("bun-version")),
    ("denoland/setup-deno", "deno", Some("deno-version")),
    ("astral-sh/setup-uv", "uv", Some("version")),
    ("azure/setup-kubectl", "kubectl", Some("version")),
    ("azure/setup-helm", "helm", Some("version")),
    ("swift-actions/setup-swift", "swift", Some("swift-version")),
];
/// Its tag is the version too.
const RUST: &str = "dtolnay/rust-toolchain";
/// It sets up a stack.
const FLUTTER: &str = "subosito/flutter-action";

/// Programs where a command starts.
const PROGRAMS: &str = r"(?:^|&&|;|\||\$\(|\bnpx|\bsudo|\bbunx|\bexec|\bbundle exec)\s*(terraform|kubectl|helm|playwright|cypress|gh|fastlane|shellcheck|hadolint)(?:\s|$)";

/// The paths of the workflows of `files`.
pub(super) fn paths(files: &dyn ProjectFiles) -> impl Iterator<Item = String> {
    let names = files.list(FOLDER).into_iter();
    let names = names.filter(|name| [".yml", ".yaml"].iter().any(|end| name.ends_with(end)));
    names.map(|name| format!("{FOLDER}/{name}"))
}

pub(super) fn look(files: &dyn ProjectFiles, hits: &mut Hits) {
    // The pattern is a constant, so it is always there.
    let programs = regex::Regex::new(PROGRAMS).ok();
    let texts = paths(files).filter_map(|path| files.text(&path).map(|text| (path, text)));
    for (path, text) in texts {
        let mut hits = hits.of(&path, Source::Workflow);
        // One that is no YAML says nothing.
        let root = parse(&text).ok().flatten();
        let jobs = root.as_ref().and_then(|root| child(root, "jobs"));
        let jobs = jobs.map(Node::pairs).unwrap_or_default();
        let steps = jobs.iter().filter_map(|(_, job)| child(job, "steps"));
        for step in steps.flat_map(Node::items).take(MOST_STEPS) {
            let text = |key: &str| child(step, key).and_then(Node::text).unwrap_or_default();
            action(step, text("uses"), &mut hits);
            for line in text("run").lines().filter(|line| !line.trim_start().starts_with('#')) {
                let found = programs.iter().flat_map(|pattern| pattern.captures_iter(line));
                let found = found.filter_map(|groups| groups.get(1));
                found.for_each(|program| hits.tool(program.as_str(), None, format!("runs `{}`", program.as_str())));
            }
        }
    }
}

fn action(step: &Node, uses: &str, hits: &mut FileHits) {
    let (name, tag) = uses.split_once('@').unwrap_or((uses, ""));
    let input = |key: &str| {
        child(step, "with")
            .and_then(|with| child(with, key))
            .and_then(Node::text)
    };
    // An expression, such as one of a matrix, is not one version.
    let is_version = |version: &&str| !version.is_empty() && !version.contains("${{") && !version.contains('\n');
    if name == FLUTTER {
        hits.stack(
            "flutter",
            input("flutter-version").filter(is_version),
            format!("uses {name}"),
        );
    }
    if let Some((_, tool, key)) = ACTIONS.iter().find(|(action, ..)| *action == name) {
        let version = key.and_then(input).or((name == RUST).then_some(tag));
        hits.tool(tool, version.filter(is_version), format!("uses {name}"));
    }
}
