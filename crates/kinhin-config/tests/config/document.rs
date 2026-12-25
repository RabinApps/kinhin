//! The file as a whole: its syntax, its version, and keys that nobody knows.

use std::error::Error;
use std::time::{Duration, Instant};

use kinhin_config::ConfigError;
use kinhin_domain::{CategorizedError, ErrorCategory, HostOs};

use crate::support::{Disk, alias_bomb, assert_loads, assert_refused, config, load_with};

// Swift: ConfigValidationMessagesTests.testYAMLSyntaxErrorIsAConfigError. The parser's own text differs.
#[test]
fn a_syntax_error_keeps_its_source() {
    let error = load_with("labels: [unterminated\n", HostOs::MacOs, &Disk::default()).unwrap_err();
    assert!(error.to_string().starts_with("config: not valid YAML — "), "{error}");
    assert!(matches!(error, ConfigError::Syntax(_)), "{error:?}");
    assert!(error.source().is_some());
    assert_eq!(error.category(), ErrorCategory::Config);
}

// Swift: ConfigValidationMessagesTests.testWrongTypedValueNamesTheKey.
#[test]
fn a_value_of_the_wrong_type_is_refused_by_key() {
    assert_refused(&[
        ("", "config must be Mapping"),
        ("# only a comment", "config must be Mapping"),
        ("[a]", "config must be Mapping"),
        ("max_runners: four", "max_runners must be Int"),
        ("vm: {cpu: lots}", "vm.cpu must be Int"),
    ]);
}

// Swift: YAMLAliasBombTests. Ten levels of ten items each, of which every one would be read.
#[test]
fn a_file_that_grows_without_end_is_refused_at_once() {
    let text = alias_bomb("x-", 10) + "accounts: *x-9\n";
    let start = Instant::now();
    load_with(&text, HostOs::MacOs, &Disk::default()).unwrap_err();
    assert!(start.elapsed() < Duration::from_secs(5));
}

// Swift: ConfigUnknownKeysTests, "Unknown keys are errors with suggestions".
#[test]
fn an_unknown_key_is_refused() {
    assert_refused(&[
        (
            "max_runner: 4",
            "unknown key 'max_runner' — did you mean 'max_runners'?. Unknown keys are rejected so a typo cannot \
             silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "max-runners: 4",
            "unknown key 'max-runners' — did you mean 'max_runners'?. Unknown keys are rejected so a typo cannot \
             silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "runnersPerVM: 2",
            "unknown key 'runnersPerVM' — did you mean 'runners_per_vm'?. Unknown keys are rejected so a typo cannot \
             silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "frobnicate: yes",
            "unknown key 'frobnicate'. Unknown keys are rejected so a typo cannot silently fall back to a default; \
             remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "max_runner: 4\nlabelz: [a]",
            "unknown key 'max_runner' — did you mean 'max_runners'?; unknown key 'labelz' — did you mean 'labels'?. \
             Unknown keys are rejected so a typo cannot silently fall back to a default; remove the key, or prefix a \
             top-level note with 'x-'",
        ),
        (
            "vm: {x-note: 1}",
            "unknown key 'vm.x-note'. Unknown keys are rejected so a typo cannot silently fall back to a default; \
             remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a/b}, {name: b, forge: gitlab, scop: a/b}]",
            "unknown key 'accounts[1].scop' — did you mean 'accounts[1].scope'?. Unknown keys are rejected so a typo \
             cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: tart, concent: true}]}",
            "unknown key 'runtimes.routes[0].concent' — did you mean 'runtimes.routes[0].consent'?. Unknown keys are \
             rejected so a typo cannot silently fall back to a default; remove the key, or prefix a top-level note \
             with 'x-'",
        ),
        (
            "projects: [{pattern: a/b, toolchains: {spec: [go@1.23.4]}}]",
            "unknown key 'projects[0].toolchains.spec' — did you mean 'projects[0].toolchains.specs'?. Unknown keys \
             are rejected so a typo cannot silently fall back to a default; remove the key, or prefix a top-level \
             note with 'x-'",
        ),
    ]);
    // Swift: ConfigUnknownKeysTests.testTopLevelUserPrefixIsIgnored.
    assert_loads(&["x-common: &common {note: shared}\nx-note: free text"]);
}

// Swift: ConfigUnknownKeysTests.testRemovedKeysKeepTheirMigrationErrorOverUnknownKeyNoise.
#[test]
fn a_key_that_is_gone_says_what_replaces_it() {
    assert_refused(&[
        (
            "repo: acme/widgets\nmax_runner: 4",
            "repo: is gone — declare the forge as an accounts: entry: accounts: [{name: github, forge: github, \
             scope: owner/name}]. `kinhin config migrate` translates the old keys",
        ),
        (
            "gitea: {url: x}",
            "gitea:/forgejo: are gone — declare each forge as an accounts: entry (accounts: [{name: gitea, forge: \
             gitea, scope: ..., instance: ...}]). `kinhin config migrate` translates the old keys",
        ),
        ("gitea: {labels: x}", "gitea.labels must be Sequence"),
        ("gitea: {scope: []}", "gitea.scope must be Scalar"),
        ("gitea: {instance: []}", "gitea.instance must be Scalar"),
        ("forgejo: [x]", "forgejo must be Mapping"),
        (
            "forgejo: {url: x}",
            "gitea:/forgejo: are gone — declare each forge as an accounts: entry (accounts: [{name: gitea, forge: \
             gitea, scope: ..., instance: ...}]). `kinhin config migrate` translates the old keys",
        ),
        // Swift: ConfigUnknownKeysTests, "provision_script".
        (
            "provision_script: ''",
            "provision_script is gone: each Tart guest OS has its own script now, tart: {macos: {provision_script: \
             ...}, linux: {provision_script: ...}}, and an images: entry can set its own provision_script. `kinhin \
             config migrate` translates the old keys",
        ),
        (
            "strict_runners_per_vm: 2",
            "strict_runners_per_vm is gone: runners_per_vm now applies in every isolation mode. Remove it and set \
             runners_per_vm: N",
        ),
    ]);
}

// Swift: ConfigUnknownKeysTests, "version".
#[test]
fn a_file_for_a_newer_kinhin_may_have_keys_it_does_not_know() {
    assert_loads(&["version: 1"]);
    let text = "version: 2\nmax_runners: 5\nfuture_section: {fancy: true}\nvm: {gpu: 1}";
    let loaded = load_with(text, HostOs::MacOs, &Disk::default()).unwrap();
    assert_eq!(loaded.config.fleet.max_runners, 5);
    assert_eq!(
        loaded.warnings,
        [
            "unknown key 'future_section' (config version 2 is newer than this kinhin's 1; ignoring)",
            "unknown key 'vm.gpu' — did you mean 'vm.cpu'? (config version 2 is newer than this kinhin's 1; ignoring)",
        ]
    );
    assert_refused(&[
        ("version: 2\nmax_runners: 0\nfuture: 1", "max_runners must be >= 1"),
        (
            "version: 0",
            "version must be a positive integer (the current schema is 1)",
        ),
        ("version: soon", "version must be Int"),
    ]);
}

// Swift: ConfigTests.testMissingAccountsIsTheTemplateState, and `ConfigLoader.parse`'s notes on the default image.
#[test]
fn a_file_with_hardly_anything_has_the_defaults() {
    let config = config("labels: [x]");
    assert_eq!(config.accounts, []);
    assert_eq!(config.max_project_images, 8);
    assert!(config.tart_enabled);
    assert!(!config.uses_host());
    let notes = |text: &str| load_with(text, HostOs::MacOs, &Disk::default()).unwrap().notes;
    assert_eq!(
        notes("labels: [x]"),
        [
            "image: is not set, so macOS runners use the default image 'tahoe-base'; set image: to name the image you \
         prepared",
        ]
    );
    assert_eq!(notes("image: mine"), <[&str; 0]>::default());
    let without_tart = "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}";
    assert_eq!(notes(without_tart), <[&str; 0]>::default());
    // Nothing else runs macOS.
    for os in [HostOs::Linux, HostOs::Windows] {
        let loaded = load_with("labels: [x]\ndocker: {image: runner}", os, &Disk::default());
        assert_eq!(loaded.unwrap().notes, <[&str; 0]>::default(), "{os:?}");
    }
}
