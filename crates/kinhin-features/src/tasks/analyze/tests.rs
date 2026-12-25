//! `TaskAnalyzerTests.swift`.

use std::fs;

use kinhin_config::{Config, Facts, Machine, load};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostArch, HostFacts, InstanceNaming, OsVersion};
use tempfile::TempDir;

use super::*;
use crate::tasks::{Placement, placement};

const REMOTE: &str = "[remote \"origin\"]\n\turl = https://me:token@github.com/acme/web.git\n";

fn config(host: HostOs, sections: &str) -> Config {
    let facts = Facts {
        host: HostFacts {
            os: host,
            arch: HostArch::Arm64,
            memory_gb: 32,
            os_version: OsVersion {
                major: 26,
                minor: 0,
                patch: 0,
            },
        },
        naming: &InstanceNaming::default(),
        home: "/Users/me",
        support_directory: "/Users/me/kinhin",
        time_zone: "UTC",
        probe: &Machine,
    };
    let account = "{name: a, forge: gitea, scope: e2e/demo, instance: \"https://git.example.com\"}";
    let text = format!("version: 1\naccounts:\n  - {account}\n{sections}\n");
    load(&text, &facts).unwrap().config
}

/// A Mac with an Apple container that has `specs`.
fn container(specs: &str) -> Images {
    let sections = format!("container: {{enabled: true, image: ci-linux, toolchains: {{specs: [{specs}]}}}}");
    Images::new(Some(&config(HostOs::MacOs, &sections)), HostOs::MacOs)
}

fn no_config(host: HostOs) -> Images {
    Images::new(None, host)
}

struct Rig(TempDir);

impl Rig {
    fn new(files: &[(&str, &str)]) -> Self {
        let disk = TempDir::new().unwrap();
        for (path, text) in files {
            let path = disk.path().join("web").join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, text).unwrap();
        }
        Self(disk)
    }

    fn at(&self, path: &str) -> String {
        self.0.path().join(path).to_str().unwrap().to_owned()
    }

    /// What is proposed for the whole folder.
    fn folder(&self, host: HostOs, images: &Images) -> Proposal {
        analyze(&SystemOs, host, images, &self.at("web")).unwrap()
    }
}

fn script(name: &str, text: &str, host: HostOs, images: &Images) -> Proposal {
    let rig = Rig::new(&[(name, text)]);
    analyze(&SystemOs, host, images, &rig.at(&format!("web/{name}"))).unwrap()
}

fn commands(proposal: &Proposal) -> Vec<&str> {
    proposal.tools.iter().map(|tool| tool.command.as_str()).collect()
}

/// Whether one of the warnings has `text`.
fn warns(proposal: &Proposal, text: &str) -> bool {
    let mut warnings = proposal.warnings.iter().map(|warning| warning.describe(HostOs::MacOs));
    warnings.any(|warning| warning.contains(text))
}

#[test]
fn a_folder_without_a_remote_runs_here() {
    let rig = Rig::new(&[(
        "Package.swift",
        "// swift-tools-version:6.2\nimport PackageDescription\n",
    )]);
    let found = rig.folder(HostOs::MacOs, &no_config(HostOs::MacOs));
    assert_eq!(found.task.run, format!("cd {} && swift test", quoted(&rig.at("web"))));
    assert_eq!((found.task.isolation, found.task.runtime), (TaskIsolation::None, None));
    assert_eq!(
        (found.languages.join(" "), commands(&found)),
        ("Swift".to_owned(), vec!["swift"])
    );
    assert_eq!(found.warnings, [ProposalWarning::NoRemoteFolder {}]);
    assert_eq!((found.task.name.as_str(), found.source.clone()), ("web", rig.at("web")));
    let expected = format!(
        "tasks:\n  - name: web\n    run: |\n      {}\n    isolation: none\n    timeout: 30m\n",
        found.task.run
    );
    assert_eq!(found.yaml(), expected);
}

#[test]
fn a_folder_without_a_remote_runs_in_powershell_on_windows() {
    let rig = Rig::new(&[("package.json", "{}")]);
    let run = rig.folder(HostOs::Windows, &no_config(HostOs::Windows)).task.run;
    let place = powershell::quoted(&rig.at("web"));
    let expected =
        format!("Set-Location -LiteralPath {place}\nnpm ci\nif ($LASTEXITCODE) {{ exit $LASTEXITCODE }}\nnpm test");
    assert_eq!(run, expected);
    let run = Rig::new(&[("a", "")])
        .folder(HostOs::Windows, &no_config(HostOs::Windows))
        .task
        .run;
    assert!(run.ends_with("\nexit 0"), "{run}");
}

#[test]
fn a_folder_with_a_remote_is_cloned_without_the_login() {
    let rig = Rig::new(&[("package.json", "{}"), (".nvmrc", "20\n"), (".git/config", REMOTE)]);
    let found = rig.folder(HostOs::MacOs, &container("node@22"));
    let clone = "git clone --depth 1 'https://github.com/acme/web.git' repo && cd repo && npm ci && npm test";
    assert_eq!(found.task.run, clone);
    assert_eq!(found.task.isolation, TaskIsolation::Strict);
    assert_eq!(
        (found.task.runtime, found.runtime),
        (Some(TaskRuntime::Container), TaskRuntime::Container)
    );
    assert_eq!(found.task.image.as_deref(), Some("ci-linux"));
    assert_eq!(found.task.profile, SandboxProfile::Node);
    assert!(found.task.network.is_empty() && found.warnings.is_empty());
    assert_eq!(
        found.tools.first().and_then(|tool| tool.spec.as_deref()),
        Some("node@20")
    );

    let run = rig.folder(HostOs::MacOs, &container("go@1.27")).task.run;
    assert_eq!(run, format!("kinhin-toolchain install node@20 || exit 1\n{clone}"));
}

#[test]
fn an_xcode_project_needs_a_mac() {
    let rig = Rig::new(&[("App.xcodeproj/project.pbxproj", "// project"), (".git/config", REMOTE)]);
    let found = rig.folder(HostOs::MacOs, &container(""));
    assert_eq!((found.task.runtime, found.task.image), (Some(TaskRuntime::Tart), None));
    assert_eq!(found.task.profile, SandboxProfile::Xcode);
    let xcode = |found: &Proposal| {
        found
            .warnings
            .iter()
            .filter(|it| it.describe(HostOs::Linux).contains("Xcode"))
            .count()
    };
    assert_eq!(xcode(&rig.folder(HostOs::MacOs, &container(""))), 2);

    // There both would say the same.
    let found = rig.folder(HostOs::Linux, &no_config(HostOs::Linux));
    assert_eq!((found.task.runtime, xcode(&found)), (Some(TaskRuntime::Docker), 1));
    assert_eq!(found.task.profile, SandboxProfile::Generic);
}

#[test]
fn a_host_without_vms_is_offered_docker() {
    let rig = Rig::new(&[("package.json", "{}"), (".nvmrc", "20\n"), (".git/config", REMOTE)]);
    let linux = Images::new(Some(&config(HostOs::Linux, "docker: {image: my-ci}")), HostOs::Linux);
    let found = rig.folder(HostOs::Linux, &linux);
    assert!(
        found
            .task
            .run
            .starts_with("kinhin-toolchain install node@20 || exit 1\ngit clone ")
    );
    assert_eq!(placement(&found.task, HostOs::Linux), Ok(Placement::Docker));
    let place = "    isolation: strict\n    runtime: docker\n    image: my-ci\n    profile: node\n    timeout: 30m\n";
    assert!(found.yaml().ends_with(place));

    let found = script("a.sh", "npm ci", HostOs::Linux, &no_config(HostOs::Linux));
    assert_eq!(
        (found.task.runtime, found.task.image),
        (Some(TaskRuntime::Docker), None)
    );
    assert_eq!(found.warnings, [ProposalWarning::ConfigUnreadable {}]);
}

#[test]
fn a_folder_that_names_no_command_is_flagged() {
    let rig = Rig::new(&[("notes.txt", "hello"), (".tool-versions", "neovim 0.10\n")]);
    let found = rig.folder(HostOs::MacOs, &no_config(HostOs::MacOs));
    assert!(found.task.run.ends_with("&& true"));
    assert!(warns(&found, "No build or test command"));
    assert!(warns(&found, "Not in the catalog, so no task can install them: neovim"));
}

#[test]
fn a_script_is_copied_into_the_task() {
    let text = "#!/bin/bash\nset -e\n\nnpm ci\nnpx jest $API_TOKEN\n";
    let found = script("check.sh", text, HostOs::MacOs, &container("go"));
    let run = format!(
        "kinhin-toolchain install node@22.23.3 || exit 1\n# kinhin: copied from {}\n{text}",
        found.source
    );
    assert_eq!(found.task.run, run);
    assert_eq!(
        (found.languages.join(" "), commands(&found)),
        ("Shell".to_owned(), vec!["npm", "npx"])
    );
    assert_eq!(
        (found.task.runtime, found.task.profile),
        (Some(TaskRuntime::Container), SandboxProfile::Node)
    );
    let names = vec!["$API_TOKEN".to_owned()];
    assert_eq!(found.warnings, [ProposalWarning::EnvironmentVariables { names }]);
    assert_eq!(found.task.name, "check");
    assert!(found.yaml().contains("\n      set -e\n\n      npm ci\n"));

    // Neither is it installed for a tool that takes no version.
    let found = script("backup.sh", "aws s3 cp a b", HostOs::MacOs, &container(""));
    assert!(found.task.run.starts_with("# kinhin: "));
    let none = Images::new(
        Some(&config(HostOs::MacOs, "container: {enabled: false, image: x}")),
        HostOs::MacOs,
    );
    assert_eq!(
        script("a.sh", "npm ci", HostOs::MacOs, &none).runtime,
        TaskRuntime::Tart
    );
    let found = script("build.sh", "xcodebuild test", HostOs::MacOs, &container("swift"));
    assert_eq!(found.task.runtime, Some(TaskRuntime::Tart));
    assert!(warns(&found, "This needs full Xcode"));
}

#[test]
fn a_file_for_another_program_than_a_shell_is_flagged() {
    let found = script(
        "report",
        "#!/usr/bin/env python3\nimport json\n",
        HostOs::MacOs,
        &container(""),
    );
    assert_eq!(found.languages, ["Python"]);
    assert!(warns(&found, "No language or tool was detected"));
    assert!(warns(&found, "The file is Python, but a task is read by a shell"));
    let found = script("report.rb", "puts 1", HostOs::MacOs, &container(""));
    assert_eq!(found.languages, ["Ruby"]);
}

#[test]
fn an_entry_with_a_control_character_is_still_yaml() {
    let found = script("a.sh", "printf '\u{1b}[1m'", HostOs::Linux, &no_config(HostOs::Linux));
    assert!(found.yaml().contains("\n    run: \"# kinhin: copied"));
    assert!(found.yaml().contains("\\u001b[1m"));
}

/// `toolchains detect` asks for this alone.
#[test]
fn the_toolchains_of_a_folder_are_found_without_a_task() {
    let rig = Rig::new(&[("go.mod", "go 1.22")]);
    let found = detect_toolchains(&SystemOs, &rig.at("web"));
    assert_eq!(found.map(|found| found.specs), Some(vec!["go@1.22".to_owned()]));
    for nothing in ["web/go.mod", "other"] {
        assert_eq!(detect_toolchains(&SystemOs, &rig.at(nothing)), None);
    }
}

#[test]
fn nothing_is_proposed_for_what_is_not_there() {
    let missing = analyze(&SystemOs, HostOs::Linux, &no_config(HostOs::Linux), "/nothing/here");
    let problem = missing.err().map(|error| error.problem);
    assert_eq!(problem, Some(SourceProblem::Missing));
}

#[cfg(unix)]
#[test]
fn a_name_with_a_line_break_runs_nothing() {
    let found = script("a\ntouch x.sh", "npm ci", HostOs::Linux, &no_config(HostOs::Linux));
    let lines: Vec<_> = found.task.run.lines().collect();
    assert_eq!(lines.len(), 2, "{lines:?}");
}
