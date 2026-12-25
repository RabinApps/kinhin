//! Proposes a task for a script or a folder that the user picked. `TaskAnalyzer.swift`.
//!
//! Two facts shape every proposal. A runner sees no folder of this machine, so the text of a script goes into `run`, and
//! a folder that cannot be cloned becomes a task without isolation. And an image only has the tools that were baked into
//! it, so the others are installed when the run starts.
//!
//! What was picked is not trusted: nothing of it is run, git included, and no link leads out of a folder.

mod entry;
mod images;
mod project;
mod remote;
mod shell;
mod source;
mod tools;
mod warning;

use std::collections::{BTreeMap, BTreeSet};

use kinhin_config::{
    Detection, MissedRuns, ProjectFiles, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskRuntime, XcodeNeed,
    detect,
};
use kinhin_core::os::Os;
use kinhin_domain::HostOs;

pub use images::Images;
pub(super) use shell::commands;
pub use source::{SourceError, SourceProblem};
pub use tools::NeededTool;
pub use warning::ProposalWarning;

use source::Source;

use super::host::powershell;
use super::quoted;

/// `timeout` of a proposed task, in seconds.
const TIMEOUT: i64 = 30 * 60;
/// What comes with Xcode.
const XCODE_IMAGE: &str = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest";

/// A task that nobody has added yet. The user looks at all of it first.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Proposal {
    /// The path that was picked.
    pub source: String,
    /// The task.
    pub task: Task,
    /// What runs it. The task itself does not say so when it has no isolation.
    pub runtime: TaskRuntime,
    /// The languages of the source.
    pub languages: Vec<String>,
    /// The tools it needs.
    pub tools: Vec<NeededTool>,
    /// What the user should know before adding it.
    pub warnings: Vec<ProposalWarning>,
}

/// Looks at the file or folder at `path`, which is absolute, for a host with `host`. It blocks.
///
/// # Errors
///
/// When there is nothing to read, or nothing that fits into a task.
pub fn analyze(os: &dyn Os, host: HostOs, images: &Images, path: &str) -> Result<Proposal, SourceError> {
    let found = match source::open(os, path)? {
        Source::Folder(folder) => look_into_folder(&folder, host, path),
        Source::Script(text) => look_into_script(&text, path),
    };
    let name = source::suggested_name(path, found.is_folder);
    Ok(found.propose(path, name, images))
}

/// Which toolchains the project in the folder at `path` needs, which is absolute. `None` when there is no such folder. It
/// blocks.
#[must_use]
pub fn detect_toolchains(os: &dyn Os, path: &str) -> Option<Detection> {
    match source::open(os, path) {
        Ok(Source::Folder(folder)) => Some(detect(&folder)),
        Ok(Source::Script(_)) | Err(_) => None,
    }
}

/// What the source says, whatever runs it.
struct Found {
    is_folder: bool,
    run: String,
    isolation: TaskIsolation,
    needs_xcode: bool,
    languages: Vec<String>,
    tools: Vec<NeededTool>,
    warnings: Vec<ProposalWarning>,
}

fn look_into_folder(files: &dyn ProjectFiles, host: HostOs, path: &str) -> Found {
    // First, while it may still read.
    let remote = files.text(".git/config").and_then(|config| remote::origin(&config));
    let Detection {
        specs,
        unmatched,
        xcode,
        ..
    } = detect(files);
    let mut warnings = Vec::new();
    let needs_xcode = xcode.is_some();
    warnings.extend(xcode.map(|XcodeNeed { version }| ProposalWarning::FullXcodeNeeded {
        image: XCODE_IMAGE.to_owned(),
        pinned_version: version,
    }));
    let commands = commands_of(files);
    if commands.is_empty() {
        warnings.push(ProposalWarning::NoCommandInFolder {});
    }
    if !unmatched.is_empty() {
        warnings.push(ProposalWarning::UnmatchedTools { names: unmatched });
    }
    let commands = match host {
        _ if !commands.is_empty() => commands,
        HostOs::MacOs | HostOs::Linux => &["true"],
        // PowerShell knows no `true`, and the shell of a container knows this too.
        HostOs::Windows => &["exit 0"],
    };
    let (run, isolation) = if let Some(remote) = remote {
        let clone = format!("git clone --depth 1 {} repo && cd repo", quoted(&remote));
        (format!("{clone} && {}", commands.join(" && ")), TaskIsolation::Strict)
    } else {
        warnings.push(ProposalWarning::NoRemoteFolder {});
        (run_in(host, path, commands), TaskIsolation::None)
    };
    let tools = tools::from_specs(specs);
    Found {
        is_folder: true,
        run,
        isolation,
        needs_xcode,
        languages: tools::languages(&tools),
        tools,
        warnings,
    }
}

fn look_into_script(text: &str, path: &str) -> Found {
    let tools: Vec<_> = commands(text).iter().filter_map(|name| tools::called(name)).collect();
    let language = shell::language(text).or_else(|| source::language(path));
    let mut warnings = Vec::new();
    if tools.is_empty() {
        warnings.push(ProposalWarning::NoLanguageOrToolInFile {});
    }
    if let Some(language) = language.filter(|language| *language != shell::SHELL) {
        warnings.push(ProposalWarning::NotAShellScript {
            language: language.to_owned(),
        });
    }
    // A line break in the name would end the comment, and what follows it would run.
    let shown = path.replace(char::is_control, "?");
    Found {
        is_folder: false,
        run: format!("# kinhin: copied from {shown}\n{text}"),
        isolation: TaskIsolation::Strict,
        needs_xcode: tools.iter().any(|tool| tool.command == "xcodebuild"),
        languages: language.into_iter().map(str::to_owned).collect(),
        tools,
        warnings,
    }
}

impl Found {
    fn propose(mut self, source: &str, name: String, images: &Images) -> Proposal {
        let is_isolated = self.isolation != TaskIsolation::None;
        let place = images.place(self.needs_xcode, is_isolated);
        let (mut image, mut profile) = (None, SandboxProfile::Generic);
        if is_isolated {
            image.clone_from(&place.image);
            profile = self.profile(place.runtime);
            self.install_missing(place.baked.as_ref());
            self.warn_about_xcode(place.runtime);
        }
        let names = shell::variables(&self.run);
        if !names.is_empty() {
            self.warnings.push(ProposalWarning::EnvironmentVariables { names });
        }
        Proposal {
            source: source.to_owned(),
            task: Task {
                name,
                run: self.run,
                schedule: None,
                runtime: is_isolated.then_some(place.runtime),
                image,
                isolation: self.isolation,
                profile,
                timeout: TIMEOUT,
                retries: 0,
                concurrency: TaskConcurrency::Forbid,
                missed: MissedRuns::Skip,
                env: BTreeMap::new(),
                secrets: BTreeMap::new(),
                network: Vec::new(),
                artifacts: Vec::new(),
                allow_read: Vec::new(),
                inspect_tls: false,
                notify: true,
            },
            runtime: place.runtime,
            languages: self.languages,
            tools: self.tools,
            warnings: self.warnings,
        }
    }

    fn profile(&self, runtime: TaskRuntime) -> SandboxProfile {
        if self.needs_xcode && runtime != TaskRuntime::Docker {
            SandboxProfile::Xcode
        } else if self.tools.iter().any(NeededTool::is_of_node) {
            SandboxProfile::Node
        } else {
            SandboxProfile::Generic
        }
    }

    /// Puts the tools that the image does not have in front of the run.
    fn install_missing(&mut self, baked: Option<&BTreeSet<String>>) {
        let Some(baked) = baked else {
            self.warnings.push(ProposalWarning::ConfigUnreadable {});
            return;
        };
        let mut missing: Vec<&str> = Vec::new();
        for spec in self.tools.iter().filter_map(|tool| tool.spec.as_deref()) {
            // `npm` and `npx` come with the same one.
            if !baked.contains(images::root(spec)) && !missing.contains(&spec) {
                missing.push(spec);
            }
        }
        if !missing.is_empty() {
            let install = format!("kinhin-toolchain install {} || exit 1\n", missing.join(" "));
            self.run.insert_str(0, &install);
        }
    }

    fn warn_about_xcode(&mut self, runtime: TaskRuntime) {
        // A folder has a warning already. Without a Mac both say the same: there is no Xcode.
        if self.needs_xcode && !(runtime == TaskRuntime::Docker && self.is_folder) {
            let image = XCODE_IMAGE.to_owned();
            self.warnings.push(ProposalWarning::NeedsFullXcode { image });
        }
    }
}

/// The first build or test command that the files of a folder suggest, in its steps.
fn commands_of(files: &dyn ProjectFiles) -> &'static [&'static str] {
    let known: [(&str, &[&str]); 14] = [
        ("Package.swift", &["swift test"]),
        ("pnpm-lock.yaml", &["pnpm install --frozen-lockfile", "pnpm test"]),
        ("package.json", &["npm ci", "npm test"]),
        ("go.mod", &["go test ./..."]),
        ("Cargo.toml", &["cargo test"]),
        ("pyproject.toml", &["python -m pytest"]),
        ("requirements.txt", &["python -m pytest"]),
        ("Gemfile", &["bundle install", "bundle exec rake"]),
        ("gradlew", &["./gradlew test"]),
        ("pom.xml", &["mvn test"]),
        ("build.gradle.kts", &["gradle test"]),
        ("mix.exs", &["mix test"]),
        ("pubspec.yaml", &["flutter test"]),
        ("Makefile", &["make test"]),
    ];
    let found = known.into_iter().find(|(file, _)| files.has(file));
    found.map_or(&[], |(_, commands)| commands)
}

/// Runs `commands` in the folder at `path` of this machine, until one fails.
fn run_in(host: HostOs, path: &str, commands: &[&str]) -> String {
    match host {
        HostOs::MacOs | HostOs::Linux => format!("cd {} && {}", quoted(path), commands.join(" && ")),
        // Its PowerShell has no `&&`.
        HostOs::Windows => {
            let commands = commands.join("\nif ($LASTEXITCODE) { exit $LASTEXITCODE }\n");
            format!("Set-Location -LiteralPath {}\n{commands}", powershell::quoted(path))
        }
    }
}

#[cfg(test)]
mod tests;
