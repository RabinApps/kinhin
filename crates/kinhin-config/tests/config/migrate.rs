//! `ConfigMigratorTests.swift`: the old keys, and what they become.

use kinhin_config::{Config, Migration, migrate};
use kinhin_domain::ForgeId;

use super::support::{config, read};

fn migrated(text: &str) -> Migration {
    let migration = migrate(text).unwrap_or_else(|error| panic!("{error}\n{text}"));
    let again = migrate(&migration.text).unwrap();
    assert_eq!(
        (again.changes.len(), &again.text),
        (0, &migration.text),
        "a second time"
    );
    // `CRLFConfigEditorTests.testMigrator`
    let windows = migrate(&text.replace('\n', "\r\n")).unwrap();
    if text.contains('\n') {
        assert_eq!(windows.text, migration.text.replace('\n', "\r\n"));
        assert_eq!(
            (&windows.changes, &windows.warnings),
            (&migration.changes, &migration.warnings)
        );
    }
    migration
}

/// The new text, which has to load.
fn loaded(text: &str) -> (Migration, Config) {
    let migration = migrated(text);
    let config = config(&migration.text);
    (migration, config)
}

fn assert_left(text: &str, warning: &str) {
    let migration = migrated(text);
    assert_eq!(migration.text, text);
    assert_eq!(migration.changes, [""; 0], "{text}");
    assert_eq!(migration.warnings, [warning], "{text}");
}

/// `testCurrentSchemaIsLeftAlone`, `testCurrentTopLevelToolchainsAreLeftAlone`
#[test]
fn a_config_of_today_stays() {
    for text in [
        "# my config\naccounts:\n  - name: github\n    forge: github\n    scope: acme/widgets\nmax_runners: 3\n",
        "toolchains:\n  specs: [\"go@1.23.4\"]\n",
        "toolchains: {specs: [uv]}\n",
        "# nothing yet",
        "- a list\n",
        "",
    ] {
        let migration = migrated(text);
        assert_eq!(migration.text, text);
        assert_eq!(migration.changes.len() + migration.warnings.len(), 0);
    }
}

/// `testNonYAMLThrows`
#[test]
fn what_is_no_yaml_is_refused() {
    let error = migrate("labels: [unterminated\n").unwrap_err().to_string();
    assert!(error.starts_with("config is not valid YAML — "), "{error}");
}

/// `scripts/golden/expected/config-migrate.txt`, byte for byte.
#[test]
fn the_golden_of_swift() {
    let golden = include_str!("../../../../scripts/golden/expected/config-migrate.txt");
    let (_, file) = golden.split_once("$ cat ../s/config.yaml\n").unwrap();
    let (file, _) = file.split_once("\n\n").unwrap();
    let (migration, _) = loaded("repo: owner/name\ntoolchains:\n  cache:\n    max_gb: 20\n");
    assert_eq!(migration.text, format!("{file}\n"));
    let lines = migration.changes.iter().map(|change| format!("migrated: {change}\n"));
    assert!(golden.contains(&lines.collect::<String>()), "{:?}", migration.changes);
    assert_eq!(migration.warnings, [""; 0]);
}

/// `testRepoBecomesTheGitHubAccount`
#[test]
fn a_repo_becomes_the_account_of_github() {
    let (migration, config) = loaded(
        "# fleet for the widgets repo\nrepo: acme/widgets # mine\nlabels: [\"self-hosted\", \"macos\"]\nmax_runners: 3   # \
         keep small",
    );
    assert_eq!(
        migration.text,
        "# fleet for the widgets repo\n# mine\n# Migrated from the old repo:/gitea:/forgejo: keys.\naccounts:\n  - name: \
         \"github\"\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [\"self-hosted\", \"macos\"]\nmax_runners: 3   \
         # keep small\n"
    );
    let account = config.accounts.first().unwrap();
    assert_eq!(
        (account.forge, account.scope.as_str()),
        (ForgeId::GitHub, "acme/widgets")
    );
    assert_eq!(migration.changes.len(), 1);
}

/// `testOrgScopeKeepsItsShape`
#[test]
fn the_scope_can_be_an_organization() {
    for (text, scope) in [
        ("repo: acme\n", "acme"),
        ("\"repo\": 'acme'", "acme"),
        ("repo: 123\n", "123"),
    ] {
        assert_eq!(loaded(text).1.accounts.first().unwrap().scope, scope);
    }
}

/// `testEmptyRepoIsJustRemoved`
#[test]
fn an_empty_key_is_just_removed() {
    let (migration, config) = loaded("repo: \"\"\ngitea:\nforgejo: ~ # none\nlabels: [a]\n");
    assert_eq!(migration.text, "# none\nlabels: [a]\n");
    assert_eq!(config.accounts, []);
    assert_eq!(
        migration.changes,
        [
            "repo: (empty) removed; there was no GitHub forge to migrate",
            "gitea: (empty) removed; there was no gitea forge to migrate",
            "forgejo: (empty) removed; there was no forgejo forge to migrate",
        ]
    );
}

/// `testGiteaAndForgejoBecomeAccounts`
#[test]
fn gitea_and_forgejo_become_accounts() {
    let (migration, config) = loaded(
        "forgejo:\n  instance: https://forge.example.com\n  scope: acme\n  # below\nrepo: acme/widgets\ngitea:\n  # my \
         server\n  instance: https://gitea.example.com # fast\n  scope: acme/widgets\n  labels: \
         [\"macos:host\"]\nmin_runners: 1\n",
    );
    assert_eq!(
        migration.text,
        "# Migrated from the old repo:/gitea:/forgejo: keys.\naccounts:\n  - name: \"github\"\n    forge: github\n    \
         scope: \"acme/widgets\"\n  - name: \"gitea\"\n    forge: gitea\n    scope: \"acme/widgets\"\n    instance: \
         \"https://gitea.example.com\"\n    labels: [\"macos:host\"]\n  - name: \"forgejo\"\n    forge: forgejo\n    scope: \
         \"acme\"\n    instance: \"https://forge.example.com\"\n  # below\n# my server\n# fast\nmin_runners: 1\n"
    );
    assert_eq!(config.accounts.len(), 3);
    assert_eq!(config.accounts.last().unwrap().forge, ForgeId::Forgejo);
    assert_eq!(migration.warnings, [""; 0]);
}

/// `testGiteaWithoutInstanceWarns`
#[test]
fn what_is_missing_or_has_no_place_is_told() {
    let migration = migrated("gitea:\n  scope: acme/widgets\n  instance: ''\n  color: red\n");
    assert_eq!(
        migration.warnings,
        [
            "gitea: has no instance; fill in `instance:` on the migrated account",
            "gitea.color dropped: there is no place for it any more",
        ]
    );
    assert!(read(&migration.text).is_err());
}

/// `testGiteaWithoutScopeIsLeftInPlaceWithAWarning`, `testFlowStyleAccountsCannotBeExtendedAndKeepTheLegacyKey`
#[test]
fn what_cannot_be_translated_stays() {
    let no_scope = "gitea: has no scope; left in place for you to convert";
    assert_left("gitea:\n  instance: https://g.example.com\nlabels: [a]\n", no_scope);
    assert_left("gitea: 5\n", no_scope);
    assert_left("repo: [a]", "repo: is not a string; left in place for you to convert");
    let accounts = "accounts: already exists in a form the migrator cannot extend (flow style?); left repo in place — \
                    add the entries by hand";
    for accounts_now in ["[{name: work, forge: gitlab, scope: group/project}]", "", "\n  a: b"] {
        assert_left(&format!("repo: acme/widgets\naccounts: {accounts_now}\n"), accounts);
    }
    let elsewhere = "repo: is not on a line of its own at the top level; left in place for you to convert";
    assert_left("{repo: acme/widgets}\n", elsewhere);
    assert_left("x: &x {repo: acme/widgets}\n<<: *x\n", elsewhere);
    assert_left(
        "provision_script: [a]\n",
        "provision_script: is not a string; left in place for you to convert",
    );
    assert_left(
        "tart: {}\nprovision_script: a.sh\n",
        "tart: already exists; left provision_script in place — move it to tart.macos.provision_script and/or \
         tart.linux.provision_script by hand",
    );
}

/// `testLegacyKeysAreAppendedToAnExistingAccountsBlock`
#[test]
fn accounts_that_are_there_get_more() {
    let (migration, config) = loaded(
        "repo: acme/widgets # old\naccounts:\n# work\n- name: work\n  forge: gitlab\n  scope: group/project # ours\nlabels: \
         [a]\n",
    );
    assert_eq!(
        migration.text,
        "# old\naccounts:\n# work\n- name: work\n  forge: gitlab\n  scope: group/project # ours\n- name: \"github\"\n  \
         forge: github\n  scope: \"acme/widgets\"\nlabels: [a]\n"
    );
    assert_eq!(config.accounts.len(), 2);
}

/// `testTheOldCachePolicyMovesOutAndTheRestStaysForTheDefaultImage`, `testTheMigratorMovesOnlyTheCachePolicyOut`
#[test]
fn the_bounds_of_the_cache_move_out() {
    let (migration, config) = loaded(
        "toolchains:\n  specs: [\"go@1.23.4\", node@22] # both\n  brew: [wget]\n  share_cache: true # why\n  cache:\n    \
         max_gb: 20 # small\n    auto_prune: yes\n    max_age_days: 30\nlabels: [a]\n",
    );
    assert_eq!(
        migration.text,
        "toolchains:\n  specs: [\"go@1.23.4\", node@22] # both\n  brew: [wget]\n# small\n# why\ntoolchain_cache:\n  \
         auto_prune: true\n  max_age_days: 30\n  max_gb: 20\nlabels: [a]\n"
    );
    assert_eq!(config.toolchain_cache.max_gb, 20);
    assert_eq!(
        migration.changes,
        ["toolchains.cache -> toolchain_cache:", "toolchains.share_cache removed"]
    );
    assert_eq!(
        migration.warnings,
        ["toolchains.share_cache dropped: set share_cache on a projects: entry instead"]
    );
    let (shared, _) = loaded("toolchains: {share_cache: true, specs: [uv]}");
    assert_eq!(shared.text, "toolchains: {specs: [uv]}\n");
    assert_eq!(shared.changes, ["toolchains.share_cache removed"]);
    let (flow, _) = loaded("toolchains: {cache: {max_gb: 5}, specs: [uv]}");
    assert_eq!(flow.text, "toolchains: {specs: [uv]}\ntoolchain_cache:\n  max_gb: 5\n");
}

#[test]
fn bounds_that_say_nothing_new_go() {
    for (text, expected, change, warnings) in [
        (
            "toolchains:\n  cache:\na: 1\n",
            "a: 1\n",
            "toolchains.cache: (empty) removed",
            &[][..],
        ),
        (
            "toolchains: {cache: {max_gb: 5}}\ntoolchain_cache: {max_gb: 6}\n",
            "toolchain_cache: {max_gb: 6}\n",
            "toolchains.cache removed",
            &["toolchains.cache dropped: toolchain_cache: already exists"],
        ),
        (
            "toolchains: {cache: {max_gb: much, max_age_days: [1], path: x}}\na: 1\n",
            "a: 1\n",
            "toolchains.cache -> toolchain_cache:",
            &[
                "toolchains.cache.max_gb dropped: there is no place for it any more",
                "toolchains.cache.max_age_days dropped: there is no place for it any more",
                "toolchains.cache.path dropped: there is no place for it any more",
            ],
        ),
    ] {
        let migration = migrated(text);
        assert_eq!(migration.text, expected);
        assert_eq!(migration.changes, [change]);
        assert_eq!(migration.warnings, warnings);
    }
}

/// `testTheTopLevelProvisionScriptMovesToBothTartGuests`, `testAnEmptyTopLevelProvisionScriptIsRemoved`
#[test]
fn the_script_moves_to_both_guests() {
    let (migration, config) = loaded("# bake my tools\nprovision_script: \"~/kinhin/provision.sh\"\nmax_runners: 3\n");
    assert_eq!(
        migration.text,
        "# bake my tools\ntart:\n  macos:\n    provision_script: \"~/kinhin/provision.sh\"\n  linux:\n    \
         provision_script: \"~/kinhin/provision.sh\"\nmax_runners: 3\n"
    );
    let script = Some("~/kinhin/provision.sh");
    assert_eq!(config.guest.tart.macos_provision_script.as_deref(), script);
    assert_eq!(config.guest.tart.linux_provision_script.as_deref(), script);
    assert!(migration.warnings.concat().contains("per guest OS"));
    for empty in ["\"\"", "' '", ""] {
        let (migration, _) = loaded(&format!("provision_script: {empty}\nmax_runners: 3\n"));
        assert_eq!(migration.text, "max_runners: 3\n");
        assert_eq!(migration.changes, ["provision_script: (empty) removed"]);
    }
}

/// `testRemovedKeyErrorsPointAtTheMigration`, `testMigratedLegacyConfigLoadsWhereTheOriginalDoesNot`
#[test]
fn each_error_about_an_old_key_is_one_that_goes_away() {
    for old in [
        "repo: acme/widgets",
        "gitea:\n  scope: a/b\n  instance: https://g.example.com",
        "forgejo:\n  scope: a/b\n  instance: https://g.example.com",
        "toolchains:\n  cache:\n    max_gb: 5",
        "provision_script: a.sh",
    ] {
        let error = read(old).unwrap_err();
        assert!(
            error.contains("`kinhin config migrate` translates the old keys"),
            "{error}"
        );
        loaded(old);
    }
}

/// What another part of the file takes from an old key would be lost with it.
#[test]
fn a_key_that_others_refer_to_is_refused() {
    let refused = "the old keys cannot be translated without changing something else; edit config.yaml directly";
    for text in [
        "repo: &r acme/widgets\nlabels: [*r]\n",
        "a: &r x\nrepo: &r acme/widgets\nlabels: [*r]\n",
    ] {
        assert_eq!(migrate(text).unwrap_err().to_string(), refused);
    }
    let listed = migrate("accounts: &a\n  - {name: b}\nb: *a\nrepo: a/b\n").unwrap_err();
    assert!(listed.to_string().contains("accounts"), "{listed}");
    let shared = migrate("a: &a {cache: {max_gb: 5}}\ntoolchains: *a\n").unwrap_err();
    assert!(shared.to_string().contains("toolchains.cache"), "{shared}");
}

/// Only a key with lines of its own can be replaced.
#[test]
fn a_merged_key_stays() {
    let text = "x: &x\n  repo: a/b\n  accounts: []\n<<: *x\ngitea: {scope: c/d, instance: 'https://git.example.com'}\n";
    let migration = migrated(text);
    assert_eq!((migration.text.as_str(), migration.changes.len()), (text, 0));
    assert_eq!(
        migration.warnings,
        [
            "repo: is not on a line of its own at the top level; left in place for you to convert",
            "accounts: already exists in a form the migrator cannot extend (flow style?); left gitea in place — add the \
             entries by hand",
        ]
    );
}

/// The loader refuses such a key, but that is no reason to touch it.
#[test]
fn a_key_that_is_no_text_stays() {
    let migration = migrated("? [a]\n: 1\nrepo: a/b\n");
    assert!(migration.text.starts_with("? [a]\n: 1\n"), "{}", migration.text);
    assert_eq!(migration.changes.len(), 1);
}
