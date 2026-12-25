//! The scripts for Tart VMs, which have the agents at home instead of in `/opt`, against the golden files.

use kinhin_bootstrap::{BootstrapError, bitbucket_guest_platform, vm};
use kinhin_domain::{IsolationMode, RegistrationGuest};

use crate::golden::assert_golden;
use crate::request::{Case, strings};

fn strict(case: Case) -> Case {
    Case {
        isolation: IsolationMode::Strict,
        ..case
    }
}

/// Runners in a sandbox.
fn sandbox(case: Case) -> Case {
    Case { sandbox: true, ..case }
}

/// Two runners that may use `sudo`.
fn two_with_sudo(case: Case) -> Case {
    Case {
        runners: 2,
        sudo: true,
        ..case
    }
}

fn lasting(case: Case) -> Case {
    Case {
        ephemeral: false,
        ..case
    }
}

/// With the values that do harm in a shell, and its own tokens.
fn hostile(case: Case) -> Case {
    let values = Case::hostile();
    Case {
        url: values.url,
        token: values.token,
        labels: values.labels,
        ..case
    }
}

#[track_caller]
fn assert_all(cases: impl IntoIterator<Item = (&'static str, Case)>) {
    for (name, case) in cases {
        let script = case.build(RegistrationGuest::TartVm).expect(name);
        assert_golden(name, script.expose());
    }
}

// TartRegistrationTests and RunnerUserIsolationTests, the scripts for Gitea
#[test]
fn gitea_and_forgejo_run_the_agent_of_the_home_directory() {
    let one = Case::default();
    assert_all([
        ("tart-gitea-shared-one", one.clone()),
        ("tart-gitea-shared-one-hostile-values", Case::hostile()),
        // Every runner of a strict VM must be good for one job.
        ("tart-gitea-strict", strict(one.clone())),
        ("tart-gitea-strict-two-with-sudo", strict(two_with_sudo(one.clone()))),
        ("tart-gitea-shared-two-with-sudo", two_with_sudo(one.clone())),
        ("tart-gitea-sandbox-one", sandbox(one)),
    ]);
}

// RunnerBootstrapJitConfigTests and GitHubRegistrationScriptTests, in a VM
#[test]
fn github_runs_the_agent_of_the_home_directory_or_copies_it() {
    let one = Case::github();
    assert_all([
        ("tart-github-shared-one", one.clone()),
        ("tart-github-shared-one", strict(one.clone())),
        ("tart-github-lasting-one", lasting(one.clone())),
        ("tart-github-shared-one-hostile-values", hostile(one.clone())),
        ("tart-github-shared-two", two_with_sudo(one.clone())),
        ("tart-github-sandbox-one", sandbox(one)),
        ("tart-github-jit-one", Case::scale_set()),
        ("tart-github-jit-sandbox-one", sandbox(Case::scale_set())),
        (
            "tart-github-jit-two-with-sudo",
            two_with_sudo(Case::two_of_a_scale_set()),
        ),
    ]);
}

// GitLabRegistrationScriptTests and GitLabTokenRevocationTests, in a VM
#[test]
fn gitlab_runs_the_agent_of_the_home_directory_or_copies_it() {
    let one = Case::gitlab();
    assert_all([
        ("tart-gitlab-shared-one", one.clone()),
        (
            "tart-gitlab-shared-one-hostile-values",
            one.clone().with_hostile_values(),
        ),
        ("tart-gitlab-strict", strict(one)),
        ("tart-gitlab-shared-two-with-sudo", two_with_sudo(Case::two_on_gitlab())),
        ("tart-gitlab-sandbox-two", sandbox(Case::two_on_gitlab())),
    ]);
}

// BuildkiteRegistrationScriptTests, in a VM
#[test]
fn buildkite_runs_the_agent_of_the_home_directory_or_copies_it() {
    let one = Case::buildkite();
    let with_the_pool = Case {
        pool_labels: Some(strings(&["self-hosted", "kinhin-docker", "x64"])),
        ..one.clone()
    };
    let two = Case {
        runners: 2,
        ..one.clone()
    };
    assert_all([
        ("tart-buildkite-shared-one", with_the_pool),
        ("tart-buildkite-shared-one-hostile-values", hostile(one.clone())),
        ("tart-buildkite-strict", strict(Case::buildkite_job("0190-j'ob"))),
        ("tart-buildkite-shared-two-with-sudo", two_with_sudo(one)),
        ("tart-buildkite-sandbox-two", sandbox(lasting(two))),
    ]);
}

// AzureRegistrationScriptTests and AzureHoldScriptTests, in a VM
#[test]
fn an_azure_agent_is_a_clone_of_the_one_at_home() {
    let one = Case::azure();
    let with_the_pool = Case {
        pool_labels: Some(strings(&["self-hosted", "kinhin-docker", "TEAM=x"])),
        ..one.clone()
    };
    let two = Case {
        runners: 2,
        ..one.clone()
    };
    assert_all([
        ("tart-azuredevops-shared-one", with_the_pool),
        ("tart-azuredevops-shared-one-hostile-values", hostile(one.clone())),
        ("tart-azuredevops-strict", strict(one.clone())),
        ("tart-azuredevops-shared-two-with-sudo", two_with_sudo(one)),
        ("tart-azuredevops-sandbox-two", sandbox(two)),
    ]);
}

// BitbucketRegistrationScriptTests, in a VM
#[test]
fn a_bitbucket_runner_checks_the_system_of_its_guest() {
    let on_linux = |case| Case {
        pool_labels: Some(strings(&["Linux"])),
        ..case
    };
    let on_macos = |case| Case {
        labels: strings(&["kinhin"]),
        ..case
    };
    assert_all([
        ("tart-bitbucket-shared-one", on_linux(Case::bitbucket())),
        ("tart-bitbucket-shared-one-on-macos", on_macos(Case::bitbucket())),
        (
            "tart-bitbucket-shared-two-with-sudo",
            on_macos(two_with_sudo(Case::two_on_bitbucket())),
        ),
        ("tart-bitbucket-sandbox-one", sandbox(Case::bitbucket())),
    ]);
    for (label, platform) in [
        ("kinhin-container", "linux.shell"),
        ("kinhin-docker", "linux.shell"),
        ("linux.shell", "linux.shell"),
        ("kinhin-linux", "macos"),
        ("macos", "macos"),
    ] {
        assert_eq!(bitbucket_guest_platform(&strings(&[label])), platform, "{label}");
    }
    assert_eq!(bitbucket_guest_platform(&[]), "macos");
}

#[test]
fn what_a_container_cannot_do_a_vm_cannot_either() {
    let guest = RegistrationGuest::TartVm;
    let two_of_a_job = Case {
        runners: 2,
        runner_tokens: [("kinhin-1-r1".to_owned(), "j-1".to_owned())].into(),
        ..Case::buildkite()
    };
    for (case, error) in [
        (strict(Case::bitbucket()), BootstrapError::StrictBitbucket),
        (strict(Case::two_on_gitlab()), BootstrapError::StrictGitLabShares),
        (strict(sandbox(Case::azure())), BootstrapError::StrictAzureShares),
        (two_of_a_job, BootstrapError::SharedBuildkiteJob("j-1".to_owned())),
    ] {
        assert_eq!(case.build(guest).err(), Some(error));
    }
}

// GuestLoginPathPreludeTests, GuestAdminLockRegistrationTests and GuestAgentStopScriptTests
#[test]
fn a_vm_gets_the_path_of_a_login_and_one_that_is_shared_is_locked_first() {
    assert_golden("tart-login-path", vm::LOGIN_PATH);
    assert_golden("tart-before-several", &vm::shared_guest_script());
}

// StrictGuestNetworkScriptTests.testThePrefixCreatesUsersBeforeTheRulesAndKeepsThemOutOfDocker
#[test]
fn strict_runners_that_share_a_vm_are_parted_and_one_can_go_alone() {
    assert_golden("tart-before-two-strict", &vm::strict_guest_script(2));
    assert_golden("tart-remove-runner", &vm::remove_runner_script(2));
}
