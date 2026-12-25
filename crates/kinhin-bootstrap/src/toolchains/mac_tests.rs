//! The scripts for macOS. The golden files were worked out from the string literals in `RunnerBootstrap+Toolchains.swift`.

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use super::{ToolchainsInstall, vm_cache_prefix};

fn config(specs: &[&str], brew: &[&str], stacks: &[&str]) -> ToolchainsConfig {
    let list = |values: &[&str]| Some(values.iter().map(|value| (*value).to_owned()).collect());
    ToolchainsConfig {
        specs: list(specs),
        brew: list(brew),
        stacks: list(stacks),
        releases: None,
    }
}

fn install(specs: &[&str], brew: &[&str], stacks: &[&str]) -> String {
    let install = ToolchainsInstall::in_mac(&config(specs, brew, stacks));
    assert!(install.skipped.is_empty());
    install.script
}

macro_rules! golden {
    ($name:literal) => {
        include_str!(concat!("../../tests/golden/toolchains/mac-", $name, ".sh")).trim_end()
    };
}

// MacToolchainsTests: testManagedScriptCoversAllSectionsAndGuards, testRustInstallsWithoutTheSharedMiseCache,
// testManagedScriptPutsHomebrewAndMiseOnPathFirst
#[test]
fn tools_come_from_homebrew_mise_npm_and_gems() {
    let specs = [
        "node@22",
        "rust",
        "php@8",
        "awscli",
        "pnpm",
        "fastlane",
        "custom:tool@2",
    ];
    let brew = ["yamllint", "wget", "dotnet-sdk", "dotnet", "go", "it's"];
    assert_eq!(install(&specs, &brew, &[]), golden!("tools"));
}

#[test]
fn stacks_bring_what_ios_needs() {
    let stacks = ["flutter@3.24.0", "react-native", "expo", "vercel@50", "nothing-like-it"];
    assert_eq!(install(&[], &[], &stacks), golden!("stacks"));
    assert!(install(&[], &[], &["flutter"]).contains("\nfvm install 'stable'\nfvm global 'stable'\n"));
}

#[test]
fn nothing_to_install_is_a_script_that_does_nothing() {
    assert_eq!(install(&[], &[], &[]), golden!("empty"));
}

#[test]
fn a_release_is_the_one_that_the_config_names() {
    let settings = ReleaseSettings {
        repository: Some("me/fork".to_owned()),
        ..ReleaseSettings::default()
    };
    let mut toolchains = config(&["trimtest@v1"], &["trimtest"], &[]);
    toolchains.releases = Some([("trimtest".to_owned(), settings)].into());
    let install = ToolchainsInstall::in_mac(&toolchains);
    assert!(install.is_unpinned, "a formula has no version");
    let address = "url='https://github.com/me/fork/releases/download/v1'/${asset}";
    assert_eq!(install.script.matches(address).count(), 1, "{}", install.script);
}

// TartLinuxTests: testTartCachePrefixResolvesTheGuestsOwnRoot
#[test]
fn a_vm_finds_the_cache_on_either_system() {
    let prefix = |specs: &[&str], brew: &[&str]| vm_cache_prefix(&config(specs, brew, &[]));
    assert_eq!(prefix(&["node@22", "pnpm"], &["wget"]).trim_end(), golden!("cache"));
    assert!(prefix(&["node"], &[]).ends_with("\"\nKINHIN_CACHE_MOUNT=\"$KINHIN_CACHE_ROOT\"\n\n"));
    // What has no cache needs none, and Flutter belongs into the image.
    assert_eq!(prefix(&[], &[]), "");
    assert!(!vm_cache_prefix(&config(&[], &[], &["flutter"])).contains("FVM"));
}
