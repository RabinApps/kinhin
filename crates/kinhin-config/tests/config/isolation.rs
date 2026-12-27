//! `isolation:` at all its levels, and `runners_per_vm` next to it.

use kinhin_domain::IsolationMode::{self, Off, Shared, Strict};

use crate::support::{Disk, assert_loads, assert_refused, config, load_with};

// Swift: IsolationConfigTests.testEachLevelParses, testAbsentKeysLeaveTheModeUnset.
#[test]
fn each_level_has_its_own_mode() {
    let set = config(
        "accounts: [{name: a, forge: github, scope: acme/web, isolation: none}]\nisolation: shared\nprojects: [{pattern: \
         acme/web, isolation: strict}]\nruntimes: {routes: [{pattern: acme/web, runtime: tart, isolation: none}]}",
    );
    assert_eq!(set.accounts[0].isolation, Some(Off));
    assert_eq!(set.fleet.isolation, Some(Shared));
    assert_eq!(set.projects[0].isolation, Some(Strict));
    assert_eq!(set.runtimes.unwrap().routes[0].isolation, Some(Off));
    assert_eq!(config("labels: [x]").fleet.isolation, None);
}

// Swift: IsolationConfigTests.testAnUnknownModeNamesTheKeyAndTheChoices, testAWildcardRouteCannotSetIsolation,
// testAHostRouteCanOnlyBeUnisolated.
#[test]
fn a_bad_mode_names_its_key_and_the_choices() {
    assert_loads(&[
        "runtimes: {routes: [{pattern: 'acme/*', runtime: tart}]}",
        "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true, isolation: none}]}",
    ]);
    assert_refused(&[
        (
            "projects: [{pattern: acme/web, isolation: strct}]",
            "projects 'acme/web' isolation must be one of strict, shared, none, got 'strct' — did you mean 'strict'?",
        ),
        (
            "runtimes: {routes: [{pattern: acme/web, runtime: tart, isolation: x}]}",
            "runtimes.routes entry 'acme/web' isolation must be one of strict, shared, none, got 'x'",
        ),
        (
            "runtimes: {routes: [{pattern: 'acme/*', runtime: tart, isolation: strict}]}",
            "runtimes.routes entry 'acme/*': a route that sets isolation must name one repository (routes match \
             exactly; for owner/* use a projects: entry)",
        ),
        (
            "runtimes: {routes: [{pattern: 'acme/*@CI', runtime: tart, isolation: strict}]}",
            "runtimes.routes entry 'acme/*@CI': a route that sets isolation must name one repository (routes match \
             exactly; for owner/* use a projects: entry)",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true, isolation: strict}]}",
            "runtimes.routes entry 'a/b': host jobs run unisolated, so isolation can only be none here (use a tart, \
             appleContainer or docker route for strict)",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true, isolation: shared}]}",
            "runtimes.routes entry 'a/b': host jobs run unisolated, so isolation can only be none here (use a tart, \
             appleContainer or docker route for shared)",
        ),
    ]);
}

/// What the runners of the first account need.
fn required(text: &str) -> IsolationMode {
    let config = config(text);
    config.required_isolation(&config.accounts[0])
}

// Swift: IsolationPolicyTests, for what one runner has to be ready for.
#[test]
fn a_runner_is_ready_for_the_strictest_job_it_can_get() {
    for (rest, expected) in [
        ("", Strict),
        ("isolation: shared", Shared),
        // The repository's own project and route say more than the fleet, and a route more than a project.
        (
            "isolation: strict\nprojects: [{pattern: Acme/Web, isolation: none}]",
            Off,
        ),
        (
            "projects: [{pattern: acme/web, isolation: none}]\nruntimes: {routes: [{pattern: ACME/web, runtime: tart, \
             isolation: shared}]}",
            Shared,
        ),
        (
            "projects: [{pattern: acme/web, isolation: none}]\nruntimes: {routes: [{pattern: acme/web, runtime: tart}]}",
            Off,
        ),
        // One workflow can only make it stricter.
        (
            "isolation: shared\nruntimes: {routes: [{pattern: acme/web@CI, runtime: tart, isolation: strict}]}",
            Strict,
        ),
        (
            "isolation: shared\nruntimes: {routes: [{pattern: acme/web@CI, runtime: tart, isolation: none}]}",
            Shared,
        ),
        // Another repository's jobs never come here.
        (
            "isolation: shared\nprojects: [{pattern: acme/api, isolation: strict}]",
            Shared,
        ),
        (
            "isolation: shared\nruntimes: {routes: [{pattern: acme/webs@CI, runtime: tart, isolation: strict}]}",
            Shared,
        ),
    ] {
        let account = "accounts: [{name: a, forge: github, scope: acme/web}]";
        assert_eq!(required(&format!("{account}\n{rest}")), expected, "{rest}");
    }
    let looser = "accounts: [{name: a, forge: github, scope: acme/web, isolation: none}]\nisolation: strict";
    assert_eq!(required(looser), Off);
}

#[test]
fn an_account_of_many_repositories_gets_the_strictest_of_them() {
    for (account, rest, expected) in [
        (
            "forge: github, scope: acme",
            "projects: [{pattern: acme/api, isolation: strict}]",
            Strict,
        ),
        (
            "forge: github, scope: acme",
            "projects: [{pattern: acme/api, isolation: none}]",
            Shared,
        ),
        (
            "forge: github, scope: acme",
            "runtimes: {routes: [{pattern: x/y, runtime: tart, isolation: strict}]}",
            Strict,
        ),
        // A GitLab path of two parts may be a group.
        (
            "forge: gitlab, scope: acme/web",
            "projects: [{pattern: acme/x, isolation: strict}]",
            Strict,
        ),
    ] {
        let text = format!("accounts: [{{name: a, {account}}}]\nisolation: shared\n{rest}");
        assert_eq!(required(&text), expected, "{text}");
    }
}

// Swift: IsolationConfigTests.testSharedGuestsAreRefusedWhereAForgeCannotKeepRunnersApart,
// testAnAccountLooserThanAStrictFleetDoesNotOptItOut, testAProjectLevelModeDoesNotOptTheFleetOut.
#[test]
fn runners_that_read_each_others_credentials_do_not_share_a_vm() {
    assert_refused(&[
        (
            "runners_per_vm: 2\naccounts: [{name: main, forge: bitbucket, scope: acme/web}]",
            "runners_per_vm is 2 but account 'main' (bitbucket) does not keep runners apart: runners in one VM could \
             read each other's credentials. Set runners_per_vm: 1, or accept the sharing with isolation: shared",
        ),
        (
            "runners_per_vm: 2\naccounts: [{name: gh, forge: github, scope: a}, {name: bb, forge: bitbucket, scope: \
             a}, {name: bk, forge: buildkite, scope: a/b}, {name: b2, forge: bitbucket, scope: b}]",
            "runners_per_vm is 2 but account 'bb' (bitbucket) does not keep runners apart: runners in one VM could \
             read each other's credentials. Set runners_per_vm: 1, or accept the sharing with isolation: shared",
        ),
        (
            "runners_per_vm: 2\nisolation: strict\naccounts: [{name: team, forge: bitbucket, scope: a/b, isolation: \
             shared}]",
            "runners_per_vm is 2 but account 'team' (bitbucket) does not keep runners apart: runners in one VM could \
             read each other's credentials. Set runners_per_vm: 1, or accept the sharing with isolation: shared",
        ),
        (
            "runners_per_vm: 2\naccounts: [{name: main, forge: bitbucket, scope: a/b}]\nprojects: [{pattern: a/b, \
             isolation: shared}]",
            "runners_per_vm is 2 but account 'main' (bitbucket) does not keep runners apart: runners in one VM could \
             read each other's credentials. Set runners_per_vm: 1, or accept the sharing with isolation: shared",
        ),
    ]);
}

// Swift: IsolationConfigTests.testSharedOrNoneOrStrictOptsOutOfTheRefusal,
// testOneRunnerPerVMAndRunnerUserForgesAreNeverRefused, testAnAccountLooserThanAStrictFleetDoesNotOptItOut.
#[test]
fn sharing_can_be_accepted_and_some_forges_keep_runners_apart() {
    assert_loads(&[
        "runners_per_vm: 1\naccounts: [{name: a, forge: bitbucket, scope: a/b}]",
        "runners_per_vm: 2\nisolation: shared\naccounts: [{name: a, forge: bitbucket, scope: a/b}]",
        "runners_per_vm: 2\nisolation: none\naccounts: [{name: a, forge: bitbucket, scope: a/b}]",
        "runners_per_vm: 2\nisolation: strict\naccounts: [{name: a, forge: bitbucket, scope: a/b}]",
        "runners_per_vm: 2\nisolation: strict\naccounts: [{name: a, forge: bitbucket, scope: a/b, isolation: shared}, \
         {name: gh, forge: github, scope: acme/api}]",
        "runners_per_vm: 3\naccounts: [{name: a, forge: github, scope: a/b}]",
        "runners_per_vm: 3\naccounts: [{name: a, forge: gitlab, scope: a/b}]",
        "runners_per_vm: 3\naccounts: [{name: a, forge: gitea, scope: a/b, instance: 'https://h'}]",
        "runners_per_vm: 3\naccounts: [{name: a, forge: forgejo, scope: a/b, instance: 'https://h'}]",
        "runners_per_vm: 3\nisolation: strict",
    ]);
}

// Swift: DoctorReportTests, for `sharedCacheWritable`.
#[test]
fn only_an_unisolated_project_writes_the_shared_cache_itself() {
    let project = "projects: [{pattern: 'acme/*', share_cache: true}, {pattern: acme/web";
    let route = "runtimes: {routes: [{pattern: 'acme/web', runtime: tart, isolation: none}]}";
    for (text, expected) in [
        (format!("{project}}}]"), false),
        (format!("isolation: none\n{project}}}]"), true),
        (
            format!("isolation: shared\n{project}, share_cache: true, isolation: none}}]"),
            true,
        ),
        (format!("{project}, isolation: none}}]"), false),
        // The route of a repository says more than its project.
        (
            format!("{project}, share_cache: true, isolation: shared}}]\n{route}"),
            true,
        ),
    ] {
        assert_eq!(config(&text).has_writable_shared_cache(), expected, "{text}");
    }
}

// Swift: DoctorReportTests, for `sharedGuestsWithoutRunnerUsers`.
#[test]
fn accounts_that_share_an_instance_without_users_of_their_own_are_exposed() {
    let accounts = "accounts: [{name: gh, forge: github, scope: acme/api}, {name: bb, forge: bitbucket, scope: a/b}]";
    for (more, most, names) in [
        ("isolation: shared\nrunners_per_vm: 3", 3, &["bb"][..]),
        ("isolation: shared\nrunners_per_vm: 1", 1, &[]),
        ("isolation: shared", 1, &[]),
        ("isolation: shared\nrunners_per_vm: 3\nrunner_sandbox: true", 3, &[]),
        // One strict runner next to an account that cannot share its VM holds all of them at one.
        ("isolation: strict\nrunners_per_vm: 3", 1, &[]),
    ] {
        let config = config(&format!("{accounts}\n{more}"));
        let exposed: Vec<_> = config.exposed_accounts().map(|account| account.name.as_str()).collect();
        assert_eq!((config.most_runners(), exposed.as_slice()), (most, names), "{more}");
    }
}

/// The notes about a config that names its image.
fn notes(text: &str) -> Vec<String> {
    let os = kinhin_domain::HostOs::MacOs;
    load_with(&format!("image: base\n{text}"), os, &Disk::default())
        .unwrap()
        .notes
}

// Swift: IsolationConfigTests.testValidateNotesSayWhatSharingAStrictVMMeans.
#[test]
fn where_strict_keeps_one_runner_is_said() {
    let single = |names: &str| {
        format!(
            "runners_per_vm is 2 but strict keeps one runner in each of these: {names} \
             (docs/isolation.md#several-strict-runners-in-one-vm)"
        )
    };
    let shared = "runners_per_vm is 2: that many strict runners share each macOS Tart VM as separate guest users without \
                  sudo, so there is no VM boundary between those jobs: a kernel exploit, or what users share (remote \
                  network, /tmp, the disk), reaches the neighbouring job. Set runners_per_vm: 1 for one job per VM \
                  (docs/isolation.md#several-strict-runners-in-one-vm)";
    let shared = || shared.to_owned();
    let held = |names: &str| {
        format!(
            "runners_per_vm is 2 but every instance gets one runner: {names} uses a forge or mode that cannot share a \
             strict VM (GitHub classic runners, Gitea and Forgejo can)"
        )
    };
    let linux = "base_image: 'ghcr.io/cirruslabs/ubuntu:latest'";
    let other = "container: {image: c}\ndocker: {image: d}";
    let off = "container: {image: c, enabled: false}\ndocker: {image: d, enabled: false}";
    let xcode = "images: [{name: xcode, labels: [xcode]}]";
    let ubuntu = format!("images: [{{name: ubuntu, labels: [ubuntu], {linux}}}]");
    for (text, expected) in [
        ("runners_per_vm: 1".to_owned(), vec![]),
        (
            format!("runners_per_vm: 2\n{linux}\n{xcode}"),
            vec![shared(), single("Linux Tart VMs")],
        ),
        (
            format!("runners_per_vm: 2\n{ubuntu}"),
            vec![shared(), single("Linux Tart VMs")],
        ),
        ("runners_per_vm: 2\nisolation: shared".to_owned(), vec![]),
        ("runners_per_vm: 2".to_owned(), vec![shared()]),
        (format!("runners_per_vm: 2\n{off}"), vec![shared()]),
        (format!("runners_per_vm: 2\n{linux}"), vec![single("Linux Tart VMs")]),
        (
            format!("runners_per_vm: 2\n{linux}\n{other}"),
            vec![single("Linux Tart VMs, Apple containers, Docker containers")],
        ),
        (
            format!("runners_per_vm: 2\n{other}"),
            vec![shared(), single("Apple containers, Docker containers")],
        ),
        (
            format!("runners_per_vm: 2\n{other}\nruntimes: {{tart: {{enabled: false}}, default: docker}}"),
            vec![single("Apple containers, Docker containers")],
        ),
        (
            "runners_per_vm: 2\naccounts: [{name: gl, forge: gitlab, scope: a}, {name: set, forge: github, scope: a, \
             scale_set: {name: s}}, {name: gh, forge: github, scope: a}]"
                .to_owned(),
            vec![held("gl, set")],
        ),
        (
            "runners_per_vm: 2\naccounts: [{name: gt, forge: gitea, scope: a, instance: 'https://h'}]".to_owned(),
            vec![shared()],
        ),
    ] {
        assert_eq!(notes(&text), expected, "{text}");
    }
}

#[test]
fn a_config_without_an_image_is_told_the_default() {
    let loaded = load_with("labels: [x]", kinhin_domain::HostOs::MacOs, &Disk::default()).unwrap();
    let note = "image: is not set, so macOS runners use the default image 'tahoe-base'; set image: to name the image you \
                prepared";
    assert_eq!(loaded.notes, [note]);
}
