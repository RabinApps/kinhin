//! The manifests, lock files and settings that say which tools a project uses. `ManifestProbe.swift`.

use serde_json::Value;

use super::ProjectFiles;
use super::hits::{Hits, Source, capture, lines, unquoted, without_comment};

/// A tool or a stack, and the files of which one is enough.
struct Marker {
    id: &'static str,
    is_stack: bool,
    files: &'static [&'static str],
}

/// Not a function: one that only runs while the crate is compiled counts as one that no test runs.
macro_rules! marker {
    ($is_stack:literal, $id:literal, $files:expr) => {
        Marker {
            id: $id,
            is_stack: $is_stack,
            files: $files,
        }
    };
}

const MARKERS: [Marker; 21] = [
    marker!(false, "pnpm", &["pnpm-lock.yaml"]),
    marker!(false, "yarn", &["yarn.lock"]),
    marker!(false, "bun", &["bun.lockb", "bun.lock"]),
    marker!(false, "deno", &["deno.json", "deno.jsonc"]),
    marker!(false, "netlify-cli", &["netlify.toml"]),
    marker!(false, "firebase-tools", &["firebase.json"]),
    marker!(true, "vercel", &["vercel.json"]),
    marker!(
        true,
        "cloudflare",
        &["wrangler.toml", "wrangler.jsonc", "wrangler.json"]
    ),
    marker!(false, "cmake", &["CMakeLists.txt"]),
    marker!(false, "just", &["Justfile", "justfile"]),
    marker!(false, "task", &["Taskfile.yml", "Taskfile.yaml"]),
    marker!(false, "helm", &["Chart.yaml"]),
    marker!(false, "kustomize", &["kustomization.yaml", "kustomization.yml"]),
    marker!(false, "elixir", &["mix.exs"]),
    marker!(false, "uv", &["uv.lock"]),
    marker!(
        false,
        "python",
        &["pyproject.toml", "requirements.txt", "Pipfile", "setup.py"]
    ),
    marker!(false, "rust", &["Cargo.toml"]),
    marker!(false, "fastlane", &["fastlane/Fastfile"]),
    marker!(false, "java", &["pom.xml"]),
    marker!(false, "maven", &["pom.xml"]),
    marker!(false, "sbt", &["build.sbt"]),
];

/// The packages of npm that are a tool.
const PACKAGES: [(&str, &str); 10] = [
    ("@playwright/test", "playwright"),
    ("cypress", "cypress"),
    ("eslint", "eslint"),
    ("firebase-tools", "firebase-tools"),
    ("netlify-cli", "netlify-cli"),
    ("nx", "nx"),
    ("playwright", "playwright"),
    ("prettier", "prettier"),
    ("turbo", "turbo"),
    ("typescript", "typescript"),
];

pub(super) const GRADLE: [&str; 4] = [
    "build.gradle",
    "build.gradle.kts",
    "settings.gradle",
    "settings.gradle.kts",
];
/// Kotlin Multiplatform often names its plugin only here.
const GRADLE_MODULES: [&str; 4] = [
    "shared/build.gradle.kts",
    "shared/build.gradle",
    "androidApp/build.gradle.kts",
    "androidApp/build.gradle",
];

/// Folders that hold what others wrote, or what a build made.
const NOT_OURS: [&str; 6] = ["node_modules", "Pods", "build", "bin", "obj", "DerivedData"];

pub(super) fn look(files: &dyn ProjectFiles, hits: &mut Hits) {
    if let Some(text) = files.text("package.json") {
        // One that is no JSON says nothing.
        let manifest: Option<Value> = serde_json::from_str(&text).ok();
        package_json(&manifest.filter(Value::is_object).unwrap_or_default(), hits);
    }
    for marker in MARKERS {
        if marker.files.iter().any(|file| files.has(file)) {
            hits.add(marker.id, marker.is_stack, None, Source::Manifest);
        }
    }
    languages(files, hits);
    let mut tool = |id: &str, version: Option<&str>| hits.tool(id, version, Source::Manifest);
    if GRADLE.iter().any(|file| files.has(file)) {
        tool("java", None);
        tool("gradle", None);
        let texts = GRADLE.iter().chain(&GRADLE_MODULES).filter_map(|file| files.text(file));
        let mut texts = texts.filter(|text| text.contains("org.jetbrains.kotlin") || text.contains("kotlin("));
        if texts.next().is_some() {
            tool("kotlin", None);
        }
    }
    if files.has("build.sbt") {
        tool("scala", None);
    }
    if let Some(text) = files.text("composer.json") {
        let manifest: Value = serde_json::from_str(&text).unwrap_or_default();
        tool("php", text_at(&manifest, &["require", "php"]));
        tool("composer", None);
    }
    let names = files.list("");
    let ends_with = |suffixes: &[&str]| names.iter().any(|name| suffixes.iter().any(|end| name.ends_with(end)));
    if ends_with(&[".csproj", ".fsproj", ".sln"]) || files.has("global.json") || has_maui_app(files, &names) {
        tool("dotnet", None);
    }
    if names
        .iter()
        .any(|name| name == "Dockerfile" || name.starts_with("Dockerfile."))
    {
        tool("hadolint", None);
    }
    if ends_with(&[".tf"]) {
        tool("terraform", None);
    }
}

/// The manifests that also say which version a language has.
fn languages(files: &dyn ProjectFiles, hits: &mut Hits) {
    let mut tool = |id: &str, version: Option<&str>| hits.tool(id, version, Source::Manifest);
    if let Some(text) = files.text("go.mod") {
        let after = |word: &str| lines(&text).find_map(|line| line.strip_prefix(word)).map(str::trim);
        // `toolchain go1.22.5` is the version. `go 1.22` is only the oldest one that will do.
        tool("go", after("toolchain go"));
        tool("go", after("go "));
    }
    if let Some(text) = files.text("Package.swift") {
        let first = lines(&text).next().unwrap_or_default();
        tool(
            "swift",
            capture(r"swift-tools-version[^0-9]*([0-9.]+)", first).as_deref(),
        );
    }
    if let Some(text) = files.text("rust-toolchain.toml") {
        tool("rust", value_of("channel", &text));
    }
    if let Some(text) = files.text("rust-toolchain") {
        // The old form has nothing but the channel.
        let mut bare = lines(&text).map(without_comment);
        let bare = bare.find(|line| !line.is_empty() && !line.starts_with('['));
        tool("rust", value_of("channel", &text).or(bare));
    }
    if let Some(text) = files.text("pyproject.toml") {
        tool("python", value_of("requires-python", &text));
        if text.contains("[tool.uv") {
            tool("uv", None);
        }
    }
    if let Some(text) = files.text("Gemfile") {
        let version = capture(r#"(?m)^\s*ruby\s[^"'\n]*["']([^"'\n]+)["']"#, &text);
        tool("ruby", version.as_deref());
        if text.contains("fastlane") {
            tool("fastlane", None);
        }
    }
    if let Some(text) = files.text("pubspec.yaml") {
        let is_flutter = text.contains("sdk: flutter");
        let id = if is_flutter { "flutter" } else { "dart" };
        hits.add(id, is_flutter, None, Source::Manifest);
    }
}

fn package_json(manifest: &Value, hits: &mut Hits) {
    if manifest.is_null() {
        return;
    }
    hits.tool("node", text_at(manifest, &["engines", "node"]), Source::Manifest);
    // In `pnpm@9.1.0+sha512.…` the version ends at the `+`.
    let manager = text_at(manifest, &["packageManager"]).and_then(|manager| manager.split_once('@'));
    if let Some((manager, version)) = manager.filter(|(name, _)| ["pnpm", "yarn", "bun"].contains(name)) {
        hits.tool(manager, version.split('+').next(), Source::Manifest);
    }
    let version = |package: &str| {
        let sections = ["devDependencies", "dependencies"].into_iter();
        let mut entries = sections.filter_map(|section| manifest.get(section)?.get(package));
        entries.next().map(|version| version.as_str().unwrap_or_default())
    };
    for (package, tool) in PACKAGES {
        if let Some(version) = version(package) {
            hits.tool(tool, Some(version), Source::Manifest);
        }
    }
    if let Some(version) = text_at(manifest, &["volta", "node"]) {
        hits.tool("node", Some(version), Source::Manifest);
    }
    // Expo brings React Native.
    let mobile = ["expo", "react-native"]
        .into_iter()
        .find(|package| version(package).is_some());
    if let Some(stack) = mobile {
        hits.stack(stack, None, Source::Manifest);
    }
    for (package, stack) in [("vercel", "vercel"), ("wrangler", "cloudflare")] {
        if let Some(version) = version(package) {
            hits.stack(stack, Some(version), Source::Manifest);
        }
    }
}

/// The text at the end of `path` in `value`.
pub(super) fn text_at<'a>(value: &'a Value, path: &[&str]) -> Option<&'a str> {
    let end = path.iter().try_fold(value, |value, key| value.get(key));
    end.and_then(Value::as_str)
}

/// The value of the TOML line `key = "value"`.
fn value_of<'a>(key: &str, text: &'a str) -> Option<&'a str> {
    let mut entries = lines(text).filter_map(|line| without_comment(line).split_once('='));
    let entry = entries.find(|(name, _)| name.trim() == key);
    entry.map(|(_, value)| unquoted(value))
}

/// Whether a project of .NET MAUI is one folder down: some keep it at `App/App.csproj`. `MobileScaffold.mauiProjectPath`
fn has_maui_app(files: &dyn ProjectFiles, names: &[String]) -> bool {
    let folders = names
        .iter()
        .filter(|name| !name.starts_with('.') && !NOT_OURS.contains(&name.as_str()));
    let mut projects = folders.flat_map(|folder| {
        let names = files.list(folder).into_iter();
        let projects = names.filter(|name| name.ends_with(".csproj"));
        projects.map(move |name| format!("{folder}/{name}"))
    });
    projects.any(|path| {
        files
            .text(&path)
            .unwrap_or_default()
            .contains("<UseMaui>true</UseMaui>")
    })
}
