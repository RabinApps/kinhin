//! `toolchains:` on each thing that can have them.

use kinhin_config::{ToolchainPlatform, advertised_labels, tool_labels};
use kinhin_domain::ToolchainsConfig;

use crate::support::{assert_loads, assert_refused, config, texts};

const CHECKSUM: &str = "sha256:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";

// Swift: ToolchainTargetsTests.testEveryTargetTakesToolchains.
#[test]
fn every_target_has_toolchains_of_its_own() {
    let config = config(&format!(
        "image: runner\ntoolchains: {{specs: [go@1.23.4]}}\nimages: [{{name: e2e, toolchains: {{specs: \
         [trimtest@v0.1.6], releases: {{trimtest: {{checksum: ' {CHECKSUM} '}}}}}}}}]\ncontainer: {{image: ci, \
         toolchains: {{specs: [uv]}}, pools: {{plain: {{labels: [linux]}}, pinned: {{image: ci2, labels: [linux], \
         toolchains: {{specs: [trimtest@latest]}}}}}}}}\ndocker: {{image: ci, toolchains: {{specs: [node@22]}}}}"
    ));
    let specs = |toolchains: &Option<ToolchainsConfig>| toolchains.as_ref().unwrap().specs.clone();
    let container = config.container.as_ref().unwrap();
    let [pinned, plain] = container.pools() else {
        panic!("two pools")
    };
    assert_eq!(specs(&config.image.toolchains), Some(texts(&["go@1.23.4"])));
    assert_eq!(
        specs(&config.docker.as_ref().unwrap().toolchains),
        Some(texts(&["node@22"]))
    );
    assert_eq!(specs(&plain.toolchains), Some(texts(&["uv"])));
    assert_eq!(specs(&pinned.toolchains), Some(texts(&["trimtest@latest"])));
    assert_eq!(
        pinned.advertised_labels(),
        Some(texts(&["linux", "trimtest", "trimtest-latest"]))
    );
    let image = &config.images[0];
    assert_eq!(image.advertised_labels(), Some(texts(&["trimtest", "trimtest-v0-1-6"])));
    let releases = image.toolchains.as_ref().unwrap().releases.clone().unwrap();
    assert_eq!(releases["trimtest"].checksum.as_deref(), Some(CHECKSUM));
    let default = config.labelled_images().pop().unwrap();
    assert_eq!(default.advertised_labels(), Some(texts(&["go", "go-1-23-4"])));
}

// Swift: ToolchainEntryValidationTests.
#[test]
fn entries_are_trimmed_and_safe_to_put_in_a_script() {
    let config = config(
        "docker: {image: i, toolchains: {specs: [\"  node@22\\n\", \"\\tpython@3.13 \\r\\n\", 'ubi:owner/repo@1.2', \
         'npm:@scope/pkg', 'go:github.com/a/b@~1.2'], brew: [\"\\nwget \", homebrew/cask/firefox, foo@1.2], stacks: \
         [expo]}}",
    );
    let toolchains = config.docker.unwrap().toolchains.unwrap();
    let specs = [
        "node@22",
        "python@3.13",
        "ubi:owner/repo@1.2",
        "npm:@scope/pkg",
        "go:github.com/a/b@~1.2",
    ];
    assert_eq!(toolchains.specs, Some(texts(&specs)));
    assert_eq!(
        toolchains.brew,
        Some(texts(&["wget", "homebrew/cask/firefox", "foo@1.2"]))
    );
    assert_eq!(toolchains.stacks, Some(texts(&["expo"])));
    assert_eq!(toolchains.releases, None);
    for hostile in [
        "a; b",
        "$(id)",
        "`id`",
        "a b",
        "x\ny",
        "a&&b",
        "a|b",
        "a>b",
        "'a'",
        "a\"b",
        "-rf",
        "a\u{a0}",
        "\u{2028}a",
        "a\u{200b}",
        "é",
    ] {
        for list in ["specs", "brew", "stacks"] {
            let entry = hostile.replace('\n', "\\n").replace('"', "\\\"");
            let text = format!("docker: {{image: i, toolchains: {{{list}: [\"{entry}\"]}}}}");
            let expected = format!(
                "docker.toolchains: toolchains.{list}: '{hostile}' contains characters that are not allowed (letters, \
                 digits and . _ + : / @ = ~ ^ * , - only; no leading '-')"
            );
            assert_refused(&[(&text, &expected)]);
        }
    }
}

// Swift: ConfigTests' and ConfigValidationMessagesTests' cases of `toolchains:`.
#[test]
fn what_a_tool_needs_is_listed_too() {
    assert_loads(&[
        "docker: {image: i, toolchains: {specs: [node, pnpm, java@temurin-21, kotlin, erlang, elixir]}}",
        "docker: {image: i, toolchains: {specs: ['anything:else@1']}}",
        "docker: {image: i, toolchains: {}}",
        "docker: {image: i, toolchains: {specs: []}}",
    ]);
    assert_refused(&[
        (
            "docker: {image: i, toolchains: {specs: [' ']}}",
            "docker.toolchains: toolchains.specs entries must not be empty",
        ),
        (
            "docker: {image: i, toolchains: {stacks: ['']}}",
            "docker.toolchains: toolchains.stacks entries must not be empty",
        ),
        (
            "docker: {image: i, toolchains: {brew: [wget, ' wget']}}",
            "docker.toolchains: toolchains.brew: duplicate entry 'wget'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [pnpm]}}",
            "docker.toolchains: toolchains: 'pnpm' requires node — add it to toolchains.specs (e.g. \"node@22\")",
        ),
        (
            "docker: {image: i, toolchains: {specs: [kotlin@2]}}",
            "docker.toolchains: toolchains: 'kotlin' requires java — add it to toolchains.specs (e.g. \
             \"java@temurin-21\")",
        ),
        (
            "docker: {image: i, toolchains: {specs: [elixir]}}",
            "docker.toolchains: toolchains: 'elixir' requires erlang — add it to toolchains.specs (e.g. \"erlang\")",
        ),
        (
            "docker: {image: i, toolchains: {stacks: [expo]}}",
            "docker.toolchains: toolchains: stack 'expo' requires node — add it to toolchains.specs (e.g. \
             \"node@22\")",
        ),
        (
            "docker: {image: i, toolchains: {stacks: [web@2]}}",
            "docker.toolchains: toolchains.stacks: unknown stack 'web' (known: flutter, expo, react-native, vercel, \
             cloudflare)",
        ),
        (
            "docker: {image: i, toolchains: {cache: {max_gb: 5}}}",
            "docker.toolchains: toolchains.cache is gone: the cache policy moved to toolchain_cache:. `kinhin config \
             migrate` translates the old keys",
        ),
    ]);
}

// Swift: ToolchainTargetsTests.testReleaseRules.
#[test]
fn a_pinned_release_has_a_checksum_and_the_latest_has_none() {
    let sum = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    let with = |spec: &str, release: &str| {
        format!("docker: {{image: i, toolchains: {{specs: ['{spec}'], releases: {{trimtest: {release}}}}}}}")
    };
    for version in ["v1.2.3", "1.2.3", "1.2.3-rc.1", "1.2.3+build", "1.2.3.4"] {
        assert_loads(&[&with(&format!("trimtest@{version}"), &format!("{{checksum: '{sum}'}}"))]);
    }
    assert_loads(&[
        "docker: {image: i, toolchains: {specs: [trimtest]}}",
        &with(
            "trimtest",
            "{repository: acme/my.tool_x, base_url: 'HTTPS://mirror.example'}",
        ),
    ]);
    let latest = with("trimtest", &format!("{{checksum: '{sum}'}}"));
    assert_refused(&[
        (
            &latest,
            "docker.toolchains: toolchains.releases.trimtest.checksum cannot be set with the latest release: its asset \
             changes with each one. Pin a version to verify a checksum",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest@v0.1.6]}}",
            "docker.toolchains: toolchains.releases.trimtest.checksum is required for a pinned version: download the \
             asset and run `sha256sum <asset>`, or use trimtest@latest",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest@v1]}}",
            "docker.toolchains: toolchains.specs: 'trimtest@v1' is not a release tag: name MAJOR.MINOR.PATCH \
             (v1.2.3) or latest",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest@1.2.x]}}",
            "docker.toolchains: toolchains.specs: 'trimtest@1.2.x' is not a release tag: name MAJOR.MINOR.PATCH \
             (v1.2.3) or latest",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest@1.2.3-]}}",
            "docker.toolchains: toolchains.specs: 'trimtest@1.2.3-' is not a release tag: name MAJOR.MINOR.PATCH \
             (v1.2.3) or latest",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest@1.2.3~1]}}",
            "docker.toolchains: toolchains.specs: 'trimtest@1.2.3~1' is not a release tag: name MAJOR.MINOR.PATCH \
             (v1.2.3) or latest",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest], releases: {trimtest: {checksum: abc}}}}",
            "docker.toolchains: toolchains.releases.trimtest.checksum must be sha256: followed by 64 hex characters, \
             got 'abc'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest], releases: {trimtest: {checksum: 'sha256:abc'}}}}",
            "docker.toolchains: toolchains.releases.trimtest.checksum must be sha256: followed by 64 hex characters, \
             got 'sha256:abc'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest], releases: {trimtest: {base_url: 'http://x'}}}}",
            "docker.toolchains: toolchains.releases.trimtest.base_url must be an https:// URL, got 'http://x'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest], releases: {trimtest: {repository: x}}}}",
            "docker.toolchains: toolchains.releases.trimtest.repository must be owner/name on GitHub, got 'x'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest], releases: {trimtest: {repository: a/b/c}}}}",
            "docker.toolchains: toolchains.releases.trimtest.repository must be owner/name on GitHub, got 'a/b/c'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [uv], releases: {trimtest: {}}}}",
            "docker.toolchains: toolchains.releases.trimtest has no matching release tool in toolchains.specs (add \
             \"trimtest@<version>\" or remove it)",
        ),
        (
            "docker: {image: i, toolchains: {specs: [trimtest, trimtest@latest]}}",
            "docker.toolchains: toolchains.specs names 'trimtest' twice: an image holds one version of it",
        ),
    ]);
}

// Swift: ToolchainTargetsTests.testAnImageRefusesAVersionItsInstallerIgnores,
// testAnIgnoredVersionIsJudgedOnTheImagesOwnPlatform.
#[test]
fn a_version_that_an_image_would_not_get_is_refused() {
    assert_loads(&[
        "toolchains: {specs: [dotnet]}",
        "toolchains: {specs: [awscli@latest]}",
        "container: {image: ci, toolchains: {specs: [awscli@2.15.0]}}",
        "projects: [{pattern: a/b, toolchains: {specs: [dotnet@8]}}]",
        "base_image: 'ghcr.io/cirruslabs/ubuntu:latest'\ntoolchains: {specs: [awscli@2.15.0]}",
    ]);
    assert_refused(&[
        (
            "toolchains: {specs: [dotnet@8.0.100]}",
            "toolchains: toolchains.specs: 'dotnet@8.0.100' names a version that dotnet's macOS installer ignores; \
             write 'dotnet'",
        ),
        (
            "toolchains: {specs: [awscli@2.15.0]}",
            "toolchains: toolchains.specs: 'awscli@2.15.0' names a version that awscli's macOS installer ignores; \
             write 'awscli'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [dotnet@8]}}",
            "docker.toolchains: toolchains.specs: 'dotnet@8' names a version that dotnet's Linux installer ignores; \
             write 'dotnet'",
        ),
    ]);
}

// Swift: ToolchainTargetsTests.testAVersionTheInstallerIgnoresAddsNoLabel,
// testOnlyTheFirstListedVersionOfAToolIsLabelled, testOnlyVersionedCatalogEntriesInstalledOnThePlatformAreLabelled.
#[test]
fn a_tool_gives_labels_for_the_version_that_is_installed() {
    let labels = |specs: &[&str], stacks: &[&str], platform| {
        let toolchains = ToolchainsConfig {
            specs: Some(texts(specs)),
            stacks: Some(texts(stacks)),
            ..ToolchainsConfig::default()
        };
        tool_labels(&toolchains, platform)
    };
    let none: [&str; 0] = [];
    for platform in [ToolchainPlatform::MacOs, ToolchainPlatform::Linux] {
        assert_eq!(
            labels(&["dotnet@8.0.100", "uv", "npm:thing@1", "go@"], &[], platform),
            none
        );
        assert_eq!(labels(&["go@1.22.0", "go@1.23.4"], &[], platform), ["go", "go-1-22-0"]);
        assert_eq!(
            labels(&["java@Temurin-21+"], &[], platform),
            ["java", "java-temurin-21"]
        );
        assert_eq!(labels(&["go@1..2_+3"], &[], platform), ["go", "go-1-2-3"]);
        assert_eq!(
            labels(&[], &["react-native@1", "flutter@3.1"], platform),
            ["flutter", "flutter-3-1"]
        );
    }
    assert_eq!(
        labels(&["awscli@2.15"], &[], ToolchainPlatform::Linux),
        ["awscli", "awscli-2-15"]
    );
    assert_eq!(labels(&["awscli@2.15"], &[], ToolchainPlatform::MacOs), none);
}

// Swift: ToolchainTargetsTests, `ToolchainLabels.advertised`.
#[test]
fn a_label_that_is_there_is_not_added_again() {
    let toolchains = ToolchainsConfig {
        specs: Some(texts(&["go@1.27"])),
        ..ToolchainsConfig::default()
    };
    for (labels, toolchains, expected) in [
        (
            Some(texts(&["mac", "Go"])),
            Some(&toolchains),
            Some(texts(&["mac", "Go", "go-1-27"])),
        ),
        (None, Some(&toolchains), Some(texts(&["go", "go-1-27"]))),
        (Some(texts(&["mac"])), None, Some(texts(&["mac"]))),
        (None, None, None),
    ] {
        let advertised = advertised_labels(labels.as_deref(), toolchains, ToolchainPlatform::Linux);
        assert_eq!(advertised, expected);
    }
}
