use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::ReleaseSettings;

use super::*;
use crate::toolchains::catalog::{STACKS, TOOLS, find_tool};

fn list(values: &[&str]) -> Vec<String> {
    values.iter().map(|value| (*value).to_owned()).collect()
}

fn install(specs: &[&str], brew: &[&str], stacks: &[&str]) -> ToolchainsInstall {
    ToolchainsInstall::new(&ToolchainsConfig {
        specs: Some(list(specs)),
        brew: Some(list(brew)),
        stacks: Some(list(stacks)),
        releases: None,
    })
}

// LinuxToolchainsTests.testUnpinnedEntriesBustTheBuildCachePerBake
#[test]
fn an_entry_without_a_version_follows_what_is_newest() {
    assert!(!install(&["go@1.27"], &[], &["flutter@3.44.0"]).is_unpinned);
    assert!(!ToolchainsInstall::new(&ToolchainsConfig::default()).is_unpinned);
    for (specs, brew, stacks) in [
        (&["go@1.27", "node"][..], &[][..], &[][..]),
        (&["go@latest"], &[], &[]),
        (&["go@"], &[], &[]),
        (&["go@1.27"], &["wget"], &[]),
        (&["go@1.27"], &[], &["flutter"]),
    ] {
        assert!(
            install(specs, brew, stacks).is_unpinned,
            "{specs:?} {brew:?} {stacks:?}"
        );
    }
}

#[test]
fn everything_in_the_catalog_says_what_it_is() {
    assert_eq!(toolchain_summary("go"), Some("Go toolchain"));
    let flutter = toolchain_summary("flutter").unwrap();
    assert!(flutter.starts_with("Flutter SDK"));
    assert_eq!(toolchain_summary("no-such-tool"), None);
}

fn trimtest(spec: &str, settings: ReleaseSettings) -> String {
    let toolchains = ToolchainsConfig {
        specs: Some(list(&[spec])),
        releases: Some(BTreeMap::from([("trimtest".to_owned(), settings)])),
        ..ToolchainsConfig::default()
    };
    ToolchainsInstall::new(&toolchains).script
}

/// The script as Swift writes it, where a failed check goes unnoticed.
fn as_swift(script: &str) -> String {
    script.replace(" || exit 1\n", "\n")
}

macro_rules! golden {
    ($name:literal) => {
        include_str!(concat!("../../tests/golden/toolchains/", $name, ".sh"))
    };
}

// These golden files are what Swift's linuxManagedToolchainsInstallScript returned for these configs.
#[test]
fn the_scripts_are_the_ones_of_swift() {
    let mise = install(
        &["go@1.23.4", "node", "rust@1.80", "awscli", "custom:tool@2", "java"],
        &[],
        &[],
    );
    assert_eq!(as_swift(&mise.script), golden!("mise"));
    let packages = install(
        &[
            "node@22",
            "pnpm",
            "typescript@5.6.2",
            "php",
            "swift",
            "fastlane",
            "dotnet",
        ],
        &["wget", "gh", "yamllint", "dotnet", "trimtest", "fastlane", "pnpm"],
        &[],
    );
    assert_eq!(as_swift(&packages.script), golden!("packages"));
    assert_eq!(packages.skipped, ["wget"]);
    let stacks = ["flutter@3.24.0", "react-native", "expo", "vercel@latest", "cloudflare"];
    let stacks = install(&["node@22"], &[], &stacks);
    assert_eq!(as_swift(&stacks.script), golden!("stacks"));
    assert_eq!(stacks.skipped, ["react-native"]);
    assert_eq!(as_swift(&install(&[], &[], &["flutter"]).script), golden!("flutter"));
    assert_eq!(install(&[], &[], &[]).script, golden!("empty"));
}

#[test]
fn a_release_comes_from_the_place_that_the_config_names() {
    let mirrored = ReleaseSettings {
        checksum: Some(format!("sha256:{}", "ab".repeat(32))),
        repository: Some("me/fork".to_owned()),
        base_url: Some("https://mirror.example/it's/releases/".to_owned()),
    };
    assert_eq!(as_swift(&trimtest("trimtest@v1.2.3", mirrored)), golden!("release"));
    let forked = ReleaseSettings {
        repository: Some("me/fork".to_owned()),
        ..ReleaseSettings::default()
    };
    assert_eq!(as_swift(&trimtest("trimtest", forked)), golden!("release-latest"));
}

#[test]
fn a_tool_that_does_not_run_fails_the_script() {
    let script = install(&["node"], &[], &[]).script;
    assert!(script.contains("\nnode --version && npm --version || exit 1\n"));
}

// Swift checks these on Linux without installing them.
#[test]
fn a_formula_of_an_npm_tool_or_a_gem_is_installed_on_linux() {
    let script = install(&[], &["pnpm", "fastlane"], &[]).script;
    assert!(script.contains("npm install -g 'pnpm'"));
    assert!(script.contains("'fastlane'"));
    assert!(script.contains("'ruby-dev'"));
}

#[test]
fn a_tool_named_twice_is_installed_once() {
    let twice = install(
        &["trimtest", "node", "node", "pnpm"],
        &["trimtest", "pnpm"],
        &["nothing-like-it"],
    );
    assert_eq!(twice, install(&["trimtest", "node", "pnpm"], &[], &[]));
}

#[test]
fn an_empty_version_is_none() {
    assert_eq!(install(&["pnpm@"], &[], &[]), install(&["pnpm"], &[], &[]));
}

// The SHA-256 of what Swift's toolchainHelperScript returned: the text itself has 256 KB.
#[test]
fn the_command_in_the_image_is_the_one_of_swift() {
    use sha2::Digest as _;
    let digest = sha2::Sha256::digest(as_swift(&helper::toolchain_helper()));
    let digest: Vec<String> = digest.iter().map(|byte| format!("{byte:02x}")).collect();
    assert_eq!(
        digest.concat(),
        "a53ac36de85933cf5e645023c189ea136fd46c11ff1cb27ad212bbc4bcafcc7b"
    );
}

#[test]
fn the_command_is_written_whole() {
    let script = helper_install_script();
    let (_, rest) = script.split_once("<<'KINHIN_TOOLCHAIN_COMMAND'\n").unwrap();
    let (command, rest) = rest.split_once("\nKINHIN_TOOLCHAIN_COMMAND\n").unwrap();
    assert_eq!(format!("{command}\n"), helper::toolchain_helper());
    assert_eq!(rest, "chmod 755 /usr/local/bin/kinhin-toolchain");
}

#[test]
fn the_catalog_names_each_thing_once_and_needs_only_what_it_has() {
    let ids = TOOLS
        .iter()
        .map(|tool| tool.id)
        .chain(STACKS.iter().map(|stack| stack.id));
    let ids: Vec<&str> = ids.collect();
    assert_eq!(ids.iter().collect::<BTreeSet<_>>().len(), ids.len());
    let needed = TOOLS.iter().filter_map(|tool| tool.requires);
    let needed = needed.chain(STACKS.iter().filter_map(|stack| stack.requires));
    assert_eq!(needed.filter(|id| find_tool(id).is_none()).count(), 0);
}
