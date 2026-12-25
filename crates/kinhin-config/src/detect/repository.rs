//! A repository on its server, of which only a few files are fetched. The other half of `RepoInspector.swift`.
//!
//! Swift asks for a shorter list, without the version files such as `.nvmrc` and without the lock files, so that what
//! `inspect` finds there differs from what `detect` finds in a checkout. Here both look at the same files.

use std::collections::{BTreeMap, BTreeSet};

use super::ProjectFiles;

/// The most bytes that are looked at of one file.
pub const MOST_FILE_BYTES: usize = 256 * 1024;
/// How many files are fetched of one repository: each is a question to the server.
const MOST_FILES: usize = 120;
/// Those of one kind that a repository can have any number of.
const MOST_OF_A_KIND: usize = 40;
/// The longest path. Only a file at a longer one that somebody made for us gets lost.
const LONGEST_PATH: usize = 300;

/// What is read for its text, wherever a checkout has it.
const TEXTS: [&str; 41] = [
    ".kinhin/config.yml",
    ".kinhin.yml",
    ".nvmrc",
    ".node-version",
    ".python-version",
    ".ruby-version",
    ".go-version",
    ".swift-version",
    ".terraform-version",
    ".bun-version",
    ".java-version",
    ".tool-versions",
    "mise.toml",
    ".mise.toml",
    ".xcode-version",
    ".fvmrc",
    ".fvm/fvm_config.json",
    "package.json",
    "go.mod",
    "Package.swift",
    "Cargo.toml",
    "rust-toolchain.toml",
    "rust-toolchain",
    "pyproject.toml",
    "Pipfile",
    "runtime.txt",
    "Gemfile",
    "pubspec.yaml",
    "composer.json",
    "mix.exs",
    "pom.xml",
    "build.gradle",
    "build.gradle.kts",
    "settings.gradle",
    "settings.gradle.kts",
    "shared/build.gradle.kts",
    "shared/build.gradle",
    "androidApp/build.gradle.kts",
    "androidApp/build.gradle",
    "gradle/wrapper/gradle-wrapper.properties",
    ".mvn/wrapper/maven-wrapper.properties",
];

/// The files of a repository: the paths of all, and the texts of those that were fetched.
#[derive(Clone, Debug, Default)]
pub struct RepositoryFiles {
    paths: BTreeSet<String>,
    texts: BTreeMap<String, String>,
}

impl RepositoryFiles {
    /// A repository with files at `paths`, of which nothing was fetched yet. A path that could mean another place is left
    /// out: it is part of the address of a file.
    #[must_use]
    pub fn new(paths: Vec<String>) -> Self {
        let is_safe = |path: &String| {
            let is_name = |part: &str| !["", ".", ".."].contains(&part);
            path.len() <= LONGEST_PATH && path.split('/').all(is_name) && !path.contains(['\\', '\0'])
        };
        Self {
            paths: paths.into_iter().filter(is_safe).collect(),
            texts: BTreeMap::new(),
        }
    }

    /// The paths of the files whose text says which tools the repository needs.
    #[must_use]
    pub fn wanted(&self) -> Vec<String> {
        let fixed = TEXTS.iter().map(|path| (*path).to_owned());
        let fixed = fixed.filter(|path| self.paths.contains(path));
        let is_workflow = |path: &str| {
            let name = path.strip_prefix(".github/workflows/");
            name.is_some_and(|name| !name.contains('/') && ends_with(name, &[".yml", ".yaml"]))
        };
        let is_terraform = |path: &str| !path.contains('/') && ends_with(path, &[".tf"]);
        // One folder down is where .NET MAUI has its project.
        let is_project = |path: &str| path.split('/').count() == 2 && ends_with(path, &[".csproj"]);
        let some = |is_wanted: &dyn Fn(&str) -> bool| {
            let paths = self.paths.iter().filter(|path| is_wanted(path));
            paths.take(MOST_OF_A_KIND).cloned().collect::<Vec<_>>()
        };
        let mut wanted: Vec<_> = fixed.collect();
        for more in [some(&is_workflow), some(&is_terraform), some(&is_project)] {
            wanted.extend(more);
        }
        wanted.truncate(MOST_FILES);
        wanted
    }

    /// Adds what a file holds. One that is too large or no text only counts as being there.
    pub fn add(&mut self, path: String, contents: Vec<u8>) {
        let text = Some(contents).filter(|contents| contents.len() <= MOST_FILE_BYTES);
        let text = text.and_then(|contents| String::from_utf8(contents).ok());
        self.texts.extend(text.map(|text| (path, text)));
    }
}

fn ends_with(name: &str, ends: &[&str]) -> bool {
    ends.iter().any(|end| name.ends_with(end))
}

impl ProjectFiles for RepositoryFiles {
    fn has(&self, path: &str) -> bool {
        self.paths.contains(path)
    }

    fn text(&self, path: &str) -> Option<String> {
        self.texts.get(path).cloned()
    }

    fn list(&self, folder: &str) -> Vec<String> {
        let prefix = if folder.is_empty() {
            String::new()
        } else {
            format!("{folder}/")
        };
        let inside = self.paths.iter().filter_map(|path| path.strip_prefix(&prefix));
        let names: BTreeSet<_> = inside.filter_map(|path| path.split('/').next()).collect();
        names.into_iter().map(str::to_owned).collect()
    }
}
