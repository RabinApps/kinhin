//! The versions that build files ask for. `BuildFileVersionProbe.swift`.

use serde_json::Value;

use super::ProjectFiles;
use super::hits::{Hits, Source, capture, said};
use super::manifests::{GRADLE, text_at};
use crate::yaml::{Node, parse};

/// A tool, the file that names its version, what that is called there, and how it is written. In one file the first pattern
/// that fits counts.
const VERSIONS: [(&str, &str, &str, &[&str]); 7] = [
    (
        "gradle",
        "gradle/wrapper/gradle-wrapper.properties",
        "wrapper",
        &[r"gradle-([\d.]+)-(?:bin|all)\.zip"],
    ),
    (
        "maven",
        ".mvn/wrapper/maven-wrapper.properties",
        "wrapper",
        &[r"apache-maven-([\d.]+)-bin"],
    ),
    (
        "java",
        "pom.xml",
        "compiler level",
        &[
            r"<maven\.compiler\.release>\s*(\d+)\s*<",
            r"<java\.version>\s*(\d+(?:\.\d+)?)\s*<",
            r"<maven\.compiler\.(?:source|target)>\s*(\d+(?:\.\d+)?)\s*<",
        ],
    ),
    ("elixir", "mix.exs", "elixir requirement", &[r#"elixir:\s*"([^"]+)""#]),
    (
        "rust",
        "Cargo.toml",
        "rust-version",
        &[r#"(?m)^\s*rust-version\s*=\s*"([^"]+)""#],
    ),
    (
        "python",
        "Pipfile",
        "python_version",
        &[r#"python_(?:full_)?version\s*=\s*"([^"]+)""#],
    ),
    ("python", "runtime.txt", "runtime", &[r"python-([\d.]+)"]),
];

/// What a file of Gradle says.
const GRADLE_VERSIONS: [(&str, &str, &str); 5] = [
    ("java", "Java toolchain", r"JavaLanguageVersion\.of\(\s*(\d+)\s*\)"),
    ("java", "jvmToolchain", r"jvmToolchain\(\s*(\d+)\s*\)"),
    (
        "java",
        "sourceCompatibility",
        r#"sourceCompatibility\s*=\s*['"]?(?:JavaVersion\.VERSION_)?(\d+(?:[._]\d+)?)"#,
    ),
    (
        "kotlin",
        "Kotlin plugin",
        r#"org\.jetbrains\.kotlin[^\n]*version\s*['"]([\d.]+)['"]"#,
    ),
    (
        "kotlin",
        "Kotlin plugin",
        r#"kotlin\(\s*"[^"]+"\s*\)\s*version\s*"([\d.]+)""#,
    ),
];

pub(super) fn look(files: &dyn ProjectFiles, hits: &mut Hits) {
    let mut found = |file: &str, tool: &str, what: &str, version: Option<String>| {
        if let Some(version) = version {
            let reason = said(what, Some(&version), what);
            hits.of(file, Source::Manifest).tool(tool, Some(&version), reason);
        }
    };
    for file in GRADLE {
        let text = files.text(file).unwrap_or_default();
        for (tool, what, pattern) in GRADLE_VERSIONS {
            // `VERSION_1_8`
            let version = capture(pattern, &text).map(|version| version.replace('_', "."));
            found(file, tool, what, version);
        }
    }
    for (tool, file, what, patterns) in VERSIONS {
        let text = files.text(file).unwrap_or_default();
        found(
            file,
            tool,
            what,
            patterns.iter().find_map(|pattern| capture(pattern, &text)),
        );
    }
    let names = files
        .list("")
        .into_iter()
        .filter(|name| name.rsplit_once('.').is_some_and(|(_, extension)| extension == "tf"));
    for name in names {
        let text = files.text(&name).unwrap_or_default();
        let version = capture(r#"required_version\s*=\s*"([^"]+)""#, &text);
        found(&name, "terraform", "required_version", version);
    }
    flutter_pin(files, hits);
    pubspec(files, hits);
}

/// FVM pins Flutter exactly.
fn flutter_pin(files: &dyn ProjectFiles, hits: &mut Hits) {
    let mut pins = [".fvmrc", ".fvm/fvm_config.json"].into_iter();
    let Some((file, text)) = pins.find_map(|file| Some((file, files.text(file)?))) else {
        return;
    };
    let pin: Value = serde_json::from_str(&text).unwrap_or_default();
    let version = text_at(&pin, &["flutter"]).or_else(|| text_at(&pin, &["flutterSdkVersion"]));
    if version.is_some() {
        let what = "fvm pins Flutter";
        hits.of(file, Source::Pin)
            .stack("flutter", version, said(what, version, what));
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
        let what = format!("environment.{key}");
        let reason = said(&what, version, &*what);
        hits.of("pubspec.yaml", Source::Manifest)
            .add(id, is_flutter, version, reason);
    }
}

/// The value of `key`. Merges are not followed: many of them in each other take for ever.
pub(super) fn child<'a>(node: &'a Node, key: &str) -> Option<&'a Node> {
    Node::find(node.pairs(), key)
}
