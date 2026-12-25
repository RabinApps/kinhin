//! The versions that build files ask for. `BuildFileVersionProbe.swift`.

use serde_json::Value;

use super::ProjectFiles;
use super::hits::{Hits, Source, capture};
use super::manifests::{GRADLE, text_at};
use crate::yaml::{Node, parse};

/// A tool, the file that names its version, and how. In one file the first pattern that fits counts.
const VERSIONS: [(&str, &str, &[&str]); 7] = [
    (
        "gradle",
        "gradle/wrapper/gradle-wrapper.properties",
        &[r"gradle-([\d.]+)-(?:bin|all)\.zip"],
    ),
    (
        "maven",
        ".mvn/wrapper/maven-wrapper.properties",
        &[r"apache-maven-([\d.]+)-bin"],
    ),
    (
        "java",
        "pom.xml",
        &[
            r"<maven\.compiler\.release>\s*(\d+)\s*<",
            r"<java\.version>\s*(\d+(?:\.\d+)?)\s*<",
            r"<maven\.compiler\.(?:source|target)>\s*(\d+(?:\.\d+)?)\s*<",
        ],
    ),
    ("elixir", "mix.exs", &[r#"elixir:\s*"([^"]+)""#]),
    ("rust", "Cargo.toml", &[r#"(?m)^\s*rust-version\s*=\s*"([^"]+)""#]),
    ("python", "Pipfile", &[r#"python_(?:full_)?version\s*=\s*"([^"]+)""#]),
    ("python", "runtime.txt", &[r"python-([\d.]+)"]),
];

/// What a file of Gradle says.
const GRADLE_VERSIONS: [(&str, &str); 5] = [
    ("java", r"JavaLanguageVersion\.of\(\s*(\d+)\s*\)"),
    ("java", r"jvmToolchain\(\s*(\d+)\s*\)"),
    (
        "java",
        r#"sourceCompatibility\s*=\s*['"]?(?:JavaVersion\.VERSION_)?(\d+(?:[._]\d+)?)"#,
    ),
    ("kotlin", r#"org\.jetbrains\.kotlin[^\n]*version\s*['"]([\d.]+)['"]"#),
    ("kotlin", r#"kotlin\(\s*"[^"]+"\s*\)\s*version\s*"([\d.]+)""#),
];

pub(super) fn look(files: &dyn ProjectFiles, hits: &mut Hits) {
    let mut found = |tool: &str, version: Option<String>| {
        if let Some(version) = version {
            hits.tool(tool, Some(&version), Source::Manifest);
        }
    };
    for text in GRADLE.iter().filter_map(|file| files.text(file)) {
        for (tool, pattern) in GRADLE_VERSIONS {
            // `VERSION_1_8`
            found(tool, capture(pattern, &text).map(|version| version.replace('_', ".")));
        }
    }
    for (tool, file, patterns) in VERSIONS {
        let text = files.text(file).unwrap_or_default();
        found(tool, patterns.iter().find_map(|pattern| capture(pattern, &text)));
    }
    let names = files
        .list("")
        .into_iter()
        .filter(|name| name.rsplit_once('.').is_some_and(|(_, extension)| extension == "tf"));
    for text in names.filter_map(|name| files.text(&name)) {
        found("terraform", capture(r#"required_version\s*=\s*"([^"]+)""#, &text));
    }
    flutter_pin(files, hits);
    pubspec(files, hits);
}

/// FVM pins Flutter exactly.
fn flutter_pin(files: &dyn ProjectFiles, hits: &mut Hits) {
    let text = files.text(".fvmrc").or_else(|| files.text(".fvm/fvm_config.json"));
    let pin: Value = serde_json::from_str(&text.unwrap_or_default()).unwrap_or_default();
    let version = text_at(&pin, &["flutter"]).or_else(|| text_at(&pin, &["flutterSdkVersion"]));
    if version.is_some() {
        hits.stack("flutter", version, Source::Pin);
    }
}

/// `environment:` has the oldest Flutter, or the range of the Dart SDK.
fn pubspec(files: &dyn ProjectFiles, hits: &mut Hits) {
    let text = files.text("pubspec.yaml").unwrap_or_default();
    // One that is no YAML says nothing.
    let root = parse(&text).ok().flatten();
    let environment = root.as_ref().and_then(|root| child(root, "environment"));
    let is_flutter = text.contains("sdk: flutter");
    let (id, key) = if is_flutter {
        ("flutter", "flutter")
    } else {
        ("dart", "sdk")
    };
    let version = environment
        .and_then(|environment| child(environment, key))
        .and_then(Node::text);
    if version.is_some() {
        hits.add(id, is_flutter, version, Source::Manifest);
    }
}

/// The value of `key`. Merges are not followed: many of them in each other take for ever.
pub(super) fn child<'a>(node: &'a Node, key: &str) -> Option<&'a Node> {
    Node::find(node.pairs(), key)
}
