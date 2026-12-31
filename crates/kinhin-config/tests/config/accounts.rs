//! `accounts:`: the forges and what kinhin serves on them.

use kinhin_config::{Account, ScaleSet};
use kinhin_domain::ForgeId::{AzureDevOps, Bitbucket, Buildkite, Forgejo, GitHub, GitLab, Gitea, KinhinRelay};
use kinhin_domain::{AccountName, ForgeId, IsolationMode};

use crate::support::{assert_loads, assert_refused, config, read, texts};

/// The only account of a config that has just this entry.
fn account(entry: &str) -> Account {
    let mut accounts = config(&format!("accounts: [{entry}]")).accounts;
    assert_eq!(accounts.len(), 1, "{entry}");
    accounts.remove(0)
}

/// An account with nothing but what every account has to say.
fn bare(name: &str, forge: ForgeId, scope: &str) -> Account {
    Account {
        name: AccountName::new(name).unwrap(),
        forge,
        scope: scope.to_owned(),
        instance: None,
        labels: None,
        allow_insecure_http: false,
        scale_set: None,
        isolation: None,
    }
}

// Swift: AccountsConfigTests, GitLabAccountConfigTests, BuildkiteAccountConfigTests, AzureDevOpsAccountConfigTests.
#[test]
fn each_forge_reads_its_own_kind_of_account() {
    let instance = |url: &str| Some(url.to_owned());
    for (entry, expected) in [
        (
            "{name: work, forge: github, scope: bigco}",
            bare("work", GitHub, "bigco"),
        ),
        (
            "{name: home, forge: gitea, scope: me/repo, instance: 'https://git.home.lan', labels: ['macos:host']}",
            Account {
                instance: instance("https://git.home.lan"),
                labels: Some(texts(&["macos:host"])),
                ..bare("home", Gitea, "me/repo")
            },
        ),
        (
            "{name: codeberg, forge: forgejo, scope: me, instance: 'https://codeberg.org/', isolation: NONE}",
            Account {
                instance: instance("https://codeberg.org/"),
                isolation: Some(IsolationMode::Off),
                ..bare("codeberg", Forgejo, "me")
            },
        ),
        (
            "{name: gitlab, forge: gitlab, scope: acme/platform/api}",
            bare("gitlab", GitLab, "acme/platform/api"),
        ),
        (
            "{name: work, forge: gitlab, scope: platform, instance: 'https://git.example.com/gitlab', labels: [macos]}",
            Account {
                instance: instance("https://git.example.com/gitlab"),
                labels: Some(texts(&["macos"])),
                ..bare("work", GitLab, "platform")
            },
        ),
        (
            "{name: ci, forge: buildkite, scope: acme/Mac Fleet}",
            bare("ci", Buildkite, "acme/Mac Fleet"),
        ),
        (
            "{name: ci, forge: buildkite, scope: acme/default, labels: [queue=macos, arch=]}",
            Account {
                labels: Some(texts(&["queue=macos", "arch="])),
                ..bare("ci", Buildkite, "acme/default")
            },
        ),
        (
            "{name: ado, forge: azuredevops, scope: Mac Fleet, instance: 'https://dev.azure.com/acme'}",
            Account {
                instance: instance("https://dev.azure.com/acme"),
                ..bare("ado", AzureDevOps, "Mac Fleet")
            },
        ),
        (
            "{name: ado, forge: azuredevops, scope: Default, instance: 'https://tfs.example.com/tfs/DefaultCollection', \
             labels: [kinhin, _x1=16]}",
            Account {
                instance: instance("https://tfs.example.com/tfs/DefaultCollection"),
                labels: Some(texts(&["kinhin", "_x1=16"])),
                ..bare("ado", AzureDevOps, "Default")
            },
        ),
        (
            "{name: bb, forge: bitbucket, scope: acme/my.repo_1, labels: [ios]}",
            Account {
                labels: Some(texts(&["ios"])),
                ..bare("bb", Bitbucket, "acme/my.repo_1")
            },
        ),
        (
            "{name: relay, forge: kinhin-relay, scope: m_1.a-B}",
            bare("relay", KinhinRelay, "m_1.a-B"),
        ),
        (
            "{name: relay, forge: kinhin-relay, scope: m1, instance: 'https://relay.example.com/'}",
            Account {
                instance: instance("https://relay.example.com/"),
                ..bare("relay", KinhinRelay, "m1")
            },
        ),
    ] {
        assert_eq!(account(entry), expected, "{entry}");
    }
}

// Swift: AccountsConfigTests.testParsesExplicitAccounts, testEmptyAccountsIsTheTemplateState.
#[test]
fn accounts_keep_their_order_and_may_be_missing() {
    let config = config(
        "accounts: [{name: work, forge: github, scope: bigco}, {name: bb, forge: bitbucket, scope: acme}]\nlabels: [x]",
    );
    let names: Vec<_> = config.accounts.iter().map(|account| account.name.to_string()).collect();
    assert_eq!(names, ["work", "bb"]);
    assert_eq!(read("labels: [x]").unwrap().accounts, []);
}

// Swift: AccountsConfigTests.testRejectsBadAccounts and the reject tests of each forge.
#[test]
fn bad_accounts_are_refused() {
    assert_refused(&[
        ("accounts: [{forge: github, scope: a}]", "accounts[0].name is required"),
        (
            "accounts: [{name: '', forge: github, scope: a}]",
            "accounts[0].name is required",
        ),
        (
            "accounts: [{name: Work, forge: github, scope: a}]",
            "accounts[0].name 'Work' must be lowercase letters, digits, '-' or '_' (max 32)",
        ),
        (
            "accounts: [{name: a, forge: github, scope: x}, {name: a, forge: github, scope: y}]",
            "duplicate account name 'a'",
        ),
        (
            "accounts: [{name: a, forge: sourcehut, scope: x}]",
            "account 'a': forge must be one of github, gitlab, gitea, forgejo, buildkite, azuredevops, bitbucket, \
             kinhin-relay",
        ),
        (
            "accounts: [{name: a, scope: x}]",
            "account 'a': forge must be one of github, gitlab, gitea, forgejo, buildkite, azuredevops, bitbucket, \
             kinhin-relay",
        ),
        (
            "accounts: [{name: a, forge: github}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: x/y/z}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: gh, forge: github, scope: a, isolation: vm}]",
            "account 'gh' isolation must be one of strict, shared, none, got 'vm'",
        ),
    ]);
}

// Swift: ConfigValueSafetyTests.testScopesCannotReshapeAPIPaths and the scope cases of each forge.
#[test]
fn a_scope_has_the_form_its_forge_gives_it() {
    assert_loads(&[
        "accounts: [{name: a, forge: github, scope: acme/widgets.v2_x-y}]",
        "accounts: [{name: a, forge: bitbucket, scope: acme}]",
        "accounts: [{name: a, forge: buildkite, scope: a-1/x/y}]",
    ]);
    assert_refused(&[
        (
            "accounts: [{name: a, forge: github, scope: 'acme/re?po'}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: 'acme/re#po'}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: acme/re%2Fpo}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: acme/..}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: ../x}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: github, scope: acme/a b}]",
            "account 'a': scope must be 'owner/name' or an org name",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: acme//api}]",
            "account 'a': scope must be a GitLab project or group path (e.g. 'group/project')",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: acme}]",
            "account 'a': scope must be 'org-slug/cluster' (the cluster's name or id)",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: 'acme/ '}]",
            "account 'a': scope must be 'org-slug/cluster' (the cluster's name or id)",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: Acme/x}]",
            "account 'a': scope must be 'org-slug/cluster' (the cluster's name or id)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: ' '}]",
            "account 'a': scope must be the agent pool's name",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: Acme}]",
            "account 'a': scope must be a workspace slug, or 'workspace/repo-slug' for one repository",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: acme/x/y}]",
            "account 'a': scope must be a workspace slug, or 'workspace/repo-slug' for one repository",
        ),
        (
            "accounts: [{name: a, forge: kinhin-relay, scope: acme/web}]",
            "account 'a': scope must be the machine id that `kinhin auth relay` saved",
        ),
        (
            "accounts: [{name: a, forge: kinhin-relay, scope: 'm 1'}]",
            "account 'a': scope must be the machine id that `kinhin auth relay` saved",
        ),
        (
            &format!(
                "accounts: [{{name: a, forge: kinhin-relay, scope: {}}}]",
                "m".repeat(129)
            ),
            "account 'a': scope must be the machine id that `kinhin auth relay` saved",
        ),
    ]);
}

// Swift: AccountsConfigTests.testGitHubEnterpriseInstanceParsesAndStaysValidated and each forge's instance cases.
#[test]
fn an_instance_is_the_address_other_paths_are_added_to() {
    assert_loads(&[
        "accounts: [{name: a, forge: github, scope: a/b, instance: 'https://github.example.com'}]",
        "accounts: [{name: a, forge: github, scope: a/b, instance: 'https://acme.ghe.com'}]",
        // Kept as Swift has it: an empty one is no error for GitHub.
        "accounts: [{name: a, forge: github, scope: a/b, instance: ''}]",
    ]);
    assert_refused(&[
        (
            "accounts: [{name: a, forge: github, scope: a, instance: 'https://github.example.com/api'}]",
            "account 'a': instance must be a base URL like https://github.example.com or https://SUB.ghe.com (no \
             /api path)",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, instance: 'http://localhost/api'}]",
            "account 'a': instance must be a base URL like https://github.example.com or https://SUB.ghe.com (no \
             /api path)",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, instance: 'http://github.example.com'}]",
            "account 'a': instance must be a base URL like https://github.example.com or https://SUB.ghe.com (no \
             /api path)",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: a, instance: 'https://git.example.com/api/v4'}]",
            "account 'a': instance must be a URL like https://gitlab.example.com (no /api)",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: a, instance: ''}]",
            "account 'a': instance must be a URL like https://gitlab.example.com (no /api)",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: a, instance: 'ftp://git.example.com'}]",
            "account 'a': instance must be a URL like https://gitlab.example.com (no /api)",
        ),
        (
            "accounts: [{name: a, forge: gitea, scope: a}]",
            "account 'a': instance is required (e.g. https://gitea.example.com)",
        ),
        (
            "accounts: [{name: a, forge: forgejo, scope: a, instance: ''}]",
            "account 'a': instance is required (e.g. https://gitea.example.com)",
        ),
        (
            "accounts: [{name: a, forge: gitea, scope: a, instance: 'https://h/api'}]",
            "account 'a': instance must be a base URL like https://gitea.example.com (no path)",
        ),
        (
            "accounts: [{name: a, forge: gitea, scope: a, instance: 'https://me:pw@h'}]",
            "account 'a': instance must be a base URL like https://gitea.example.com (no path)",
        ),
        (
            "accounts: [{name: a, forge: gitea, scope: a, instance: 'https://h?x=1'}]",
            "account 'a': instance must be a base URL like https://gitea.example.com (no path)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: Default}]",
            "account 'a': instance is required (the organization URL, e.g. https://dev.azure.com/acme)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: Default, instance: 'https://dev.azure.com/acme/_apis'}]",
            "account 'a': instance must be an organization URL like https://dev.azure.com/acme",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: a/b, instance: 'https://buildkite.example.com'}]",
            "account 'a': Buildkite is hosted only; remove instance",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: a, instance: 'https://bitbucket.example.com'}]",
            "account 'a': Bitbucket is hosted only; remove instance",
        ),
        (
            "accounts: [{name: a, forge: kinhin-relay, scope: m, instance: 'https://relay.example.com/api'}]",
            "account 'a': instance must be a Kinhin Relay server URL like https://relay.kinhin.dev (no path)",
        ),
    ]);
}

#[test]
fn labels_have_the_form_the_forge_gives_them() {
    assert_refused(&[
        (
            "accounts: [{name: a, forge: github, scope: a/b, labels: ['macos:host']}]",
            "account 'a': labels select runners with `runs-on:`, which GitHub does not use",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: a, labels: []}]",
            "account 'a': labels must be non-empty when present",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: a/b, labels: [macos]}]",
            "account 'a': labels must be agent tags like 'queue=kinhin' (key=value)",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: a/b, labels: [' =x']}]",
            "account 'a': labels must be agent tags like 'queue=kinhin' (key=value)",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: a/b, labels: []}]",
            "account 'a': labels must be agent tags like 'queue=kinhin' (key=value)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: D, instance: 'https://h/a', labels: ['macos:host']}]",
            "account 'a': labels must be agent capabilities like 'kinhin' or 'xcode=16' (letters, digits and _)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: D, instance: 'https://h/a', labels: [\"x=\\t\"]}]",
            "account 'a': labels must be agent capabilities like 'kinhin' or 'xcode=16' (letters, digits and _)",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: D, instance: 'https://h/a', labels: []}]",
            "account 'a': labels must be agent capabilities like 'kinhin' or 'xcode=16' (letters, digits and _)",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: a, labels: [ios, macos]}]",
            "account 'a': labels are extra runs-on selectors; 'self.hosted', 'macos' and 'linux.shell' are added \
             automatically",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: a, labels: []}]",
            "account 'a': labels must be non-empty when present",
        ),
        (
            "accounts: [{name: a, forge: kinhin-relay, scope: m, labels: [ios]}]",
            "account 'a': labels do not apply to Kinhin Relay; remove labels",
        ),
    ]);
}

// Swift: InsecureHTTPAccountConfigTests.
#[test]
fn plain_http_has_to_be_asked_for() {
    let account = account(
        "{name: lab, forge: gitea, scope: me/repo, instance: 'http://git.lan:3000', allow_insecure_http: true}",
    );
    assert!(account.allow_insecure_http);
    assert_eq!(account.instance.as_deref(), Some("http://git.lan:3000"));
    assert_loads(&[
        "accounts: [{name: a, forge: gitea, scope: a/b, instance: 'http://localhost:3000'}]",
        "accounts: [{name: a, forge: gitea, scope: a/b, instance: 'http://git.localhost'}]",
        "accounts: [{name: a, forge: gitea, scope: a/b, instance: 'http://127.0.0.1'}]",
        "accounts: [{name: a, forge: gitlab, scope: a/b, instance: 'https://gitlab.example.com'}]",
        "accounts: [{name: a, forge: gitlab, scope: a/b, allow_insecure_http: false}]",
    ]);
    assert_refused(&[
        (
            "accounts: [{name: a, forge: gitea, scope: a/b, instance: 'http://git.lan:3000'}]",
            "account 'a': instance http://git.lan:3000 uses plain http, which sends the access token in cleartext. \
             Use https, or set allow_insecure_http: true on this account if the network is trusted",
        ),
        (
            "accounts: [{name: a, forge: forgejo, scope: a, instance: 'http://git.lan', allow_insecure_http: no}]",
            "account 'a': instance http://git.lan uses plain http, which sends the access token in cleartext. Use \
             https, or set allow_insecure_http: true on this account if the network is trusted",
        ),
        (
            "accounts: [{name: a, forge: gitlab, scope: a/b, instance: 'http://git.lan'}]",
            "account 'a': instance http://git.lan uses plain http, which sends the access token in cleartext. Use \
             https, or set allow_insecure_http: true on this account if the network is trusted",
        ),
        (
            "accounts: [{name: a, forge: azuredevops, scope: D, instance: 'http://tfs.lan/tfs/D'}]",
            "account 'a': instance http://tfs.lan/tfs/D uses plain http, which sends the access token in cleartext. \
             Use https, or set allow_insecure_http: true on this account if the network is trusted",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, allow_insecure_http: true}]",
            "account 'a': allow_insecure_http applies to self-hosted forges (gitlab, gitea, forgejo, azuredevops, \
             kinhin-relay) only",
        ),
        (
            "accounts: [{name: a, forge: buildkite, scope: a/b, allow_insecure_http: false}]",
            "account 'a': allow_insecure_http applies to self-hosted forges (gitlab, gitea, forgejo, azuredevops, \
             kinhin-relay) only",
        ),
        (
            "accounts: [{name: a, forge: bitbucket, scope: a, allow_insecure_http: true}]",
            "account 'a': allow_insecure_http applies to self-hosted forges (gitlab, gitea, forgejo, azuredevops, \
             kinhin-relay) only",
        ),
    ]);
}

// Swift: AccountsConfigTests.testParsesScaleSetAndRejectsItOnNonGitHubAccounts,
// testAScaleSetValueWithANewlineCannotInjectKeys.
#[test]
fn a_scale_set_is_for_github_and_has_a_name() {
    let set = |entry: &str| account(&format!("{{name: a, forge: github, scope: a/b, scale_set: {entry}}}")).scale_set;
    let named = |runner_group: Option<&str>| {
        Some(ScaleSet {
            name: "kinhin".to_owned(),
            runner_group: runner_group.map(str::to_owned),
        })
    };
    assert_eq!(set("{name: kinhin, runner_group: default}"), named(Some("default")));
    assert_eq!(set("{name: kinhin}"), named(None));
    assert_eq!(set("{}"), None);
    assert_refused(&[
        (
            "accounts: [{name: a, forge: gitea, scope: a, instance: 'https://h', scale_set: {name: k}}]",
            "account 'a': scale_set is github-only",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, scale_set: {runner_group: default}}]",
            "account 'a': scale_set.name is required",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, scale_set: {name: ''}}]",
            "account 'a': scale_set.name is required",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, scale_set: {name: \"k\\nrunner_group: x\"}}]",
            "account 'a': scale_set.name 'k\nrunner_group: x' is not a valid runs-on label",
        ),
        (
            "accounts: [{name: a, forge: github, scope: a, scale_set: {name: k, runner_group: ''}}]",
            "account 'a': scale_set.runner_group must not be empty",
        ),
    ]);
}

// Swift: GitLabAccountConfigTests.testRejectsNonEphemeralVMs, testNonEphemeralVMsRemainValidForOtherForges.
#[test]
fn a_gitlab_runner_needs_a_vm_that_ends_with_its_job() {
    assert!(
        !config("vm: {ephemeral: false}\naccounts: [{name: gh, forge: github, scope: acme/api}]")
            .vm
            .ephemeral
    );
    assert_refused(&[(
        "vm: {ephemeral: false}\naccounts: [{name: gl, forge: gitlab, scope: acme/api}]",
        "account 'gl': GitLab runners take one job and delete themselves, so vm.ephemeral must be true (a persistent \
         VM would sit idle after its first job)",
    )]);
}

// Swift: HostScopeValidationTests.
#[test]
fn a_route_to_the_host_needs_accounts_of_one_repository() {
    assert!(!config("accounts: [{name: main, forge: github, scope: acme}]").uses_host());
    for (forge, scope) in [
        ("github", "acme/scripts"),
        ("gitlab", "acme/scripts"),
        ("gitlab", "acme/platform/api"),
    ] {
        let config = config(&format!(
            "accounts: [{{name: main, forge: {forge}, scope: {scope}}}]\nruntimes: {{routes: [{{pattern: acme/scripts, \
             runtime: host, consent: true}}]}}"
        ));
        assert!(config.uses_host(), "{scope}");
    }
    assert_refused(&[
        (
            "accounts: [{name: main, forge: kinhin-relay, scope: m-1}]\nruntimes: {routes: [{pattern: acme/scripts, \
             runtime: host, consent: true}]}",
            "account 'main' (scope 'm-1') would expose host mode to everything in that scope: the host runner \
             registers at the account's scope, so any workflow there could run unisolated on your Mac. With a \
             runtime 'host' route, give every account a single-repository scope (owner/name)",
        ),
        (
            "accounts: [{name: main, forge: github, scope: acme}]\nruntimes: {routes: [{pattern: acme/scripts, \
             runtime: host, consent: true}]}",
            "account 'main' (scope 'acme') would expose host mode to everything in that scope: the host runner \
             registers at the account's scope, so any workflow there could run unisolated on your Mac. With a \
             runtime 'host' route, give every account a single-repository scope (owner/name)",
        ),
        (
            "accounts: [{name: main, forge: gitlab, scope: acme}]\nruntimes: {routes: [{pattern: acme/scripts, \
             runtime: host, consent: true}]}",
            "account 'main' (scope 'acme') would expose host mode to everything in that scope: the host runner \
             registers at the account's scope, so any workflow there could run unisolated on your Mac. With a \
             runtime 'host' route, give every account a single-repository scope (owner/name)",
        ),
        (
            "accounts: [{name: main, forge: buildkite, scope: acme/ci}]\nruntimes: {routes: [{pattern: acme/scripts, \
             runtime: host, consent: true}]}",
            "account 'main' (scope 'acme/ci') would expose host mode to everything in that scope: the host runner \
             registers at the account's scope, so any workflow there could run unisolated on your Mac. With a \
             runtime 'host' route, give every account a single-repository scope (owner/name)",
        ),
        (
            "accounts: [{name: main, forge: azuredevops, scope: Default, instance: 'https://h/a'}]\nruntimes: \
             {routes: [{pattern: acme/scripts, runtime: host, consent: true}]}",
            "account 'main' (scope 'Default') would expose host mode to everything in that scope: the host runner \
             registers at the account's scope, so any workflow there could run unisolated on your Mac. With a \
             runtime 'host' route, give every account a single-repository scope (owner/name)",
        ),
    ]);
}

/// `InsecureHTTPTests`
#[test]
fn plain_http_shows_the_token_to_the_network() {
    let at = |instance: &str, allowed: &str| {
        account(&format!(
            "{{name: a, forge: gitea, scope: me, instance: '{instance}'{allowed}}}"
        ))
    };
    let mut open = at("http://git.home.lan", ", allow_insecure_http: true");
    assert!(open.sends_token_in_cleartext());
    assert_eq!(open.plain_http_problem(), None);
    open.allow_insecure_http = false;
    let problem = open.plain_http_problem().unwrap();
    assert!(problem.contains("allow_insecure_http: true"), "{problem}");
    for safe in ["https://git.home.lan", "http://127.0.0.1:3000"] {
        let account = at(safe, "");
        assert!(!account.sends_token_in_cleartext(), "{safe}");
        assert_eq!(account.plain_http_problem(), None, "{safe}");
    }
}
