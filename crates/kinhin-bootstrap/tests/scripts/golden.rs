//! Whole scripts against the golden files.

use kinhin_bootstrap::container::{self, CacheVariable};
use kinhin_bootstrap::{
    BootstrapError, RunnerVersion, azure_agent_install_script, bitbucket_runner_install_script,
    buildkite_agent_install_script, gitea_runner_install_script, github_runner_install_script,
    gitlab_runner_install_script,
};
use kinhin_domain::{ForgeId, IsolationMode, LinuxPlatform, RegistrationGuest};

use crate::request::{Case, strings};

macro_rules! golden {
    ($($name:literal),* $(,)?) => {
        /// Every golden file, by name.
        pub const GOLDEN: &[(&str, &str)] = &[$(($name, include_str!(concat!("../golden/", $name, ".sh")))),*];
    };
}

golden![
    "azuredevops-lasting-one",
    "azuredevops-lasting-two-hostile-values",
    "azuredevops-sandbox-one-lasting-without-labels",
    "azuredevops-sandbox-two",
    "azuredevops-shared-one",
    "azuredevops-shared-one-hostile-values",
    "azuredevops-shared-two-with-sudo",
    "azuredevops-shared-two-without-labels",
    "azuredevops-strict",
    "azuredevops-strict-hostile-values",
    "bitbucket-sandbox-one",
    "bitbucket-sandbox-two",
    "bitbucket-shared-one",
    "bitbucket-shared-one-hostile-values",
    "bitbucket-shared-two-hostile-values",
    "bitbucket-shared-two-with-sudo",
    "buildkite-lasting-one",
    "buildkite-sandbox-one-with-a-job",
    "buildkite-sandbox-two",
    "buildkite-shared-one",
    "buildkite-shared-one-hostile-values",
    "buildkite-shared-two-hostile-values",
    "buildkite-shared-two-with-sudo",
    "buildkite-strict",
    "docker-everything-then-gitea-shared-one",
    "forgejo-sandbox-two",
    "forgejo-shared-three",
    "forgejo-strict",
    "gitea-sandbox-one",
    "gitea-shared-one",
    "gitea-shared-one-hostile-values",
    "gitea-shared-two-hostile-values",
    "gitea-shared-two-with-sudo",
    "gitea-shared-two-with-toolchains",
    "gitea-strict",
    "gitea-strict-hostile-values",
    "github-jit-one",
    "github-jit-one-hostile-values",
    "github-jit-sandbox-one",
    "github-jit-two-with-sudo",
    "github-lasting-one",
    "github-sandbox-one",
    "github-shared-one",
    "github-shared-one-hostile-values",
    "github-shared-two",
    "github-shared-two-hostile-values",
    "gitlab-sandbox-one",
    "gitlab-sandbox-two",
    "gitlab-shared-one",
    "gitlab-shared-one-hostile-values",
    "gitlab-shared-two-hostile-values",
    "gitlab-shared-two-with-sudo",
    "gitlab-strict",
    "gitlab-strict-hostile-values",
    "image-azure-agent-amd64",
    "image-azure-agent-arm64",
    "image-bitbucket-runner-amd64",
    "image-bitbucket-runner-arm64",
    "image-buildkite-agent-amd64",
    "image-buildkite-agent-arm64",
    "image-docker",
    "image-gitea-runner-arm64",
    "image-gitea-runner-newer-amd64",
    "image-github-runner-amd64",
    "image-github-runner-arm64",
    "image-gitlab-runner-amd64",
    "image-gitlab-runner-arm64",
    "image-prerequisites",
    "tart-azuredevops-sandbox-two",
    "tart-azuredevops-shared-one",
    "tart-azuredevops-shared-one-hostile-values",
    "tart-azuredevops-shared-two-with-sudo",
    "tart-azuredevops-strict",
    "tart-before-several",
    "tart-before-two-strict",
    "tart-bitbucket-sandbox-one",
    "tart-bitbucket-shared-one",
    "tart-bitbucket-shared-one-on-macos",
    "tart-bitbucket-shared-two-with-sudo",
    "tart-buildkite-sandbox-two",
    "tart-buildkite-shared-one",
    "tart-buildkite-shared-one-hostile-values",
    "tart-buildkite-shared-two-with-sudo",
    "tart-buildkite-strict",
    "tart-gitea-sandbox-one",
    "tart-gitea-shared-one",
    "tart-gitea-shared-one-hostile-values",
    "tart-gitea-shared-two-with-sudo",
    "tart-gitea-strict",
    "tart-gitea-strict-two-with-sudo",
    "tart-github-jit-one",
    "tart-github-jit-sandbox-one",
    "tart-github-jit-two-with-sudo",
    "tart-github-lasting-one",
    "tart-github-sandbox-one",
    "tart-github-shared-one",
    "tart-github-shared-one-hostile-values",
    "tart-github-shared-two",
    "tart-gitlab-sandbox-two",
    "tart-gitlab-shared-one",
    "tart-gitlab-shared-one-hostile-values",
    "tart-gitlab-shared-two-with-sudo",
    "tart-gitlab-strict",
    "tart-login-path",
    "tart-remove-runner",
];

/// Compares every byte, and names the first line that differs instead of printing both scripts.
#[track_caller]
pub fn assert_golden(name: &str, script: &str) {
    let (_, golden) = GOLDEN.iter().find(|(known, _)| *known == name).expect(name);
    let pairs = script.split('\n').zip(golden.split('\n'));
    for (number, (actual, expected)) in (1..).zip(pairs) {
        assert_eq!(actual, expected, "{name}, line {number}");
    }
    assert!(
        script == *golden,
        "{name}: {} bytes, not {}",
        script.len(),
        golden.len()
    );
}

#[test]
fn a_container_gets_the_script_swift_builds() {
    let gitea = Case::default();
    let forgejo = Case::forgejo();
    let strict = IsolationMode::Strict;
    for (name, case) in [
        ("gitea-shared-one", gitea.clone()),
        (
            "forgejo-shared-three",
            Case {
                runners: 3,
                ..forgejo.clone()
            },
        ),
        (
            "gitea-shared-two-with-sudo",
            Case {
                runners: 2,
                sudo: true,
                ..gitea.clone()
            },
        ),
        (
            "gitea-strict",
            Case {
                isolation: strict,
                ..gitea.clone()
            },
        ),
        (
            "forgejo-strict",
            Case {
                isolation: strict,
                ..forgejo.clone()
            },
        ),
        (
            "gitea-sandbox-one",
            Case {
                sandbox: true,
                ..gitea.clone()
            },
        ),
        (
            "forgejo-sandbox-two",
            Case {
                runners: 2,
                sandbox: true,
                ..forgejo
            },
        ),
        ("gitea-shared-one-hostile-values", Case::hostile()),
        (
            "gitea-shared-two-hostile-values",
            Case {
                runners: 2,
                ..Case::hostile()
            },
        ),
        (
            "gitea-strict-hostile-values",
            Case {
                isolation: strict,
                ..Case::hostile()
            },
        ),
    ] {
        assert_golden(name, &case.script());
    }
}

// LinuxBakeScriptTests, RunnerBootstrapQuotingTests and RunnerUserIsolationTests, the scripts for GitHub
#[test]
fn a_container_for_github_gets_the_script_swift_builds() {
    let github = Case::github();
    let hostile = Case {
        forge: ForgeId::GitHub,
        ..Case::hostile()
    };
    for (name, case) in [
        ("github-shared-one", github.clone()),
        // It has no strict variant: nothing hides a credential that is good for one job.
        (
            "github-shared-one",
            Case {
                isolation: IsolationMode::Strict,
                runners: 0,
                sudo: true,
                ..github.clone()
            },
        ),
        (
            "github-lasting-one",
            Case {
                ephemeral: false,
                ..github.clone()
            },
        ),
        ("github-shared-one-hostile-values", hostile.clone()),
        (
            "github-shared-two",
            Case {
                runners: 2,
                sudo: true,
                ..github.clone()
            },
        ),
        ("github-shared-two-hostile-values", Case { runners: 2, ..hostile }),
        (
            "github-sandbox-one",
            Case {
                sandbox: true,
                ..github
            },
        ),
    ] {
        assert_golden(name, &case.script());
    }
}

// GitLabRegistrationScriptTests, GitLabTokenRevocationTests and RunnerSandboxScriptTests
#[test]
fn a_container_for_gitlab_gets_the_script_swift_builds() {
    let (one, two) = (Case::gitlab(), Case::two_on_gitlab());
    let strict = Case {
        isolation: IsolationMode::Strict,
        ..one.clone()
    };
    let sandbox = |case| Case { sandbox: true, ..case };
    for (name, case) in [
        ("gitlab-shared-one", one.clone()),
        // One runner is root, and takes one job whatever the settings say.
        (
            "gitlab-shared-one",
            Case {
                runners: 0,
                sudo: true,
                ephemeral: false,
                ..one.clone()
            },
        ),
        ("gitlab-shared-one-hostile-values", one.clone().with_hostile_values()),
        ("gitlab-strict", strict.clone()),
        ("gitlab-strict-hostile-values", strict.with_hostile_values()),
        (
            "gitlab-shared-two-with-sudo",
            Case {
                sudo: true,
                ..two.clone()
            },
        ),
        ("gitlab-shared-two-hostile-values", two.clone().with_hostile_values()),
        ("gitlab-sandbox-one", sandbox(one)),
        ("gitlab-sandbox-two", sandbox(two)),
    ] {
        assert_golden(name, &case.script());
    }
}

// GitLabTokenRevocationTests, a strict instance with several runners or a sandbox
#[test]
fn what_no_script_of_gitlab_can_do_is_refused() {
    let guest = RegistrationGuest::LinuxContainer;
    let strict = |case| Case {
        isolation: IsolationMode::Strict,
        ..case
    };
    for case in [
        Case::two_on_gitlab(),
        Case {
            sandbox: true,
            ..Case::gitlab()
        },
    ] {
        let error = strict(case).build(guest).err();
        assert_eq!(error, Some(BootstrapError::StrictGitLabShares));
    }
    let unknown = Case {
        runners: 2,
        ..Case::gitlab()
    };
    let missing = BootstrapError::MissingRunnerToken("kinhin-1-r1".to_owned());
    assert_eq!(unknown.build(guest).err(), Some(missing));
}

// BuildkiteRegistrationScriptTests and RunnerSandboxScriptTests
#[test]
fn a_container_for_buildkite_gets_the_script_swift_builds() {
    let one = Case::buildkite();
    let two = Case {
        runners: 2,
        ..one.clone()
    };
    let hostile = Case {
        forge: ForgeId::Buildkite,
        ..Case::hostile()
    };
    for (name, case) in [
        // What the pool runs on is a tag. Its other labels mean nothing to Buildkite.
        (
            "buildkite-shared-one",
            Case {
                pool_labels: Some(strings(&["self-hosted", "kinhin-docker", "x64"])),
                sudo: true,
                ..one.clone()
            },
        ),
        (
            "buildkite-lasting-one",
            Case {
                ephemeral: false,
                ..one
            },
        ),
        (
            "buildkite-strict",
            Case {
                isolation: IsolationMode::Strict,
                ..Case::buildkite_job("0190-j'ob")
            },
        ),
        ("buildkite-shared-one-hostile-values", hostile.clone()),
        (
            "buildkite-shared-two-with-sudo",
            Case {
                sudo: true,
                ..two.clone()
            },
        ),
        (
            "buildkite-shared-two-hostile-values",
            Case {
                runners: 2,
                ephemeral: false,
                ..hostile
            },
        ),
        (
            "buildkite-sandbox-two",
            Case {
                sandbox: true,
                ephemeral: false,
                ..two
            },
        ),
        (
            "buildkite-sandbox-one-with-a-job",
            Case {
                sandbox: true,
                ..Case::buildkite_job("j-1")
            },
        ),
    ] {
        assert_golden(name, &case.script());
    }
}

// BuildkiteRegistrationScriptTests, a job for several agents
#[test]
fn the_token_of_one_job_is_not_for_several_agents() {
    let case = Case {
        runners: 2,
        runner_tokens: [("kinhin-1-r1".to_owned(), "j-1".to_owned())].into(),
        ..Case::buildkite()
    };
    assert_eq!(
        case.build(RegistrationGuest::LinuxContainer).err(),
        Some(BootstrapError::SharedBuildkiteJob("j-1".to_owned()))
    );
}

// AzureRegistrationScriptTests, AzureHoldScriptTests and RunnerSandboxScriptTests
#[test]
fn a_container_for_azure_gets_the_script_swift_builds() {
    let one = Case::azure();
    let lasting = |case| Case {
        ephemeral: false,
        ..case
    };
    let two = |case| Case { runners: 2, ..case };
    let strict = |case| Case {
        isolation: IsolationMode::Strict,
        ..case
    };
    let sandbox = |case| Case { sandbox: true, ..case };
    let without_labels = Case {
        labels: Vec::new(),
        ..one.clone()
    };
    let hostile = Case {
        forge: ForgeId::AzureDevOps,
        ..Case::hostile()
    };
    for (name, case) in [
        // What the pool runs on is a capability too, and a label of the account wins over the pool's.
        (
            "azuredevops-shared-one",
            Case {
                pool_labels: Some(strings(&["self-hosted", "kinhin-docker", "TEAM=x"])),
                ..one.clone()
            },
        ),
        ("azuredevops-lasting-one", lasting(one.clone())),
        ("azuredevops-shared-one-hostile-values", hostile.clone()),
        ("azuredevops-strict", strict(one.clone())),
        ("azuredevops-strict-hostile-values", strict(hostile.clone())),
        (
            "azuredevops-shared-two-with-sudo",
            Case {
                sudo: true,
                ..two(one.clone())
            },
        ),
        ("azuredevops-shared-two-without-labels", two(without_labels.clone())),
        ("azuredevops-lasting-two-hostile-values", two(lasting(hostile))),
        ("azuredevops-sandbox-two", two(sandbox(one))),
        (
            "azuredevops-sandbox-one-lasting-without-labels",
            sandbox(lasting(without_labels)),
        ),
    ] {
        assert_golden(name, &case.script());
    }
}

// AzureHoldScriptTests, a strict instance with several agents or a sandbox
#[test]
fn a_strict_instance_of_azure_has_one_agent_without_a_sandbox() {
    let (several, sandbox) = (2, true);
    for (runners, sandbox) in [(several, false), (1, sandbox)] {
        let case = Case {
            isolation: IsolationMode::Strict,
            runners,
            sandbox,
            ..Case::azure()
        };
        let error = case.build(RegistrationGuest::LinuxContainer).err();
        assert_eq!(error, Some(BootstrapError::StrictAzureShares));
    }
}

// BitbucketRegistrationScriptTests and RunnerSandboxScriptTests
#[test]
fn a_container_for_bitbucket_gets_the_script_swift_builds() {
    let (one, two) = (Case::bitbucket(), Case::two_on_bitbucket());
    let sandbox = |case| Case { sandbox: true, ..case };
    for (name, case) in [
        ("bitbucket-shared-one", one.clone()),
        ("bitbucket-shared-one-hostile-values", one.clone().with_hostile_values()),
        (
            "bitbucket-shared-two-with-sudo",
            Case {
                sudo: true,
                ..two.clone()
            },
        ),
        ("bitbucket-shared-two-hostile-values", two.clone().with_hostile_values()),
        ("bitbucket-sandbox-one", sandbox(one)),
        ("bitbucket-sandbox-two", sandbox(two)),
    ] {
        assert_golden(name, &case.script());
    }
}

#[test]
fn what_no_script_of_bitbucket_can_do_is_refused() {
    let guest = RegistrationGuest::LinuxContainer;
    let strict = Case {
        isolation: IsolationMode::Strict,
        ..Case::bitbucket()
    };
    assert_eq!(strict.build(guest).err(), Some(BootstrapError::StrictBitbucket));
    let unknown = Case {
        runners: 2,
        ..Case::bitbucket()
    };
    let missing = BootstrapError::MissingBitbucketBundle("kinhin-1-r1".to_owned());
    assert_eq!(unknown.build(guest).err(), Some(missing));
}

// Written from the Swift source of these scripts, not by running it.
#[test]
fn a_runner_of_a_scale_set_starts_with_its_config() {
    let sandbox = Case {
        sandbox: true,
        ..Case::scale_set()
    };
    let two = Case {
        sudo: true,
        ..Case::two_of_a_scale_set()
    };
    for (name, case) in [
        ("github-jit-one", Case::scale_set()),
        ("github-jit-one-hostile-values", Case::scale_set().with_hostile_values()),
        ("github-jit-sandbox-one", sandbox),
        ("github-jit-two-with-sudo", two),
    ] {
        assert_golden(name, &case.script());
    }
}

#[test]
fn a_runner_of_a_scale_set_without_a_config_is_refused() {
    let case = Case {
        runners: 2,
        ..Case::scale_set()
    };
    let missing = BootstrapError::MissingJitConfig("kinhin-1-r1".to_owned());
    assert_eq!(case.build(RegistrationGuest::LinuxContainer).err(), Some(missing));
}

// GiteaOneJobRegistrationTests.testOnlyStrictRegistersEphemeral: `none` registers as `shared` does.
#[test]
fn settings_without_an_effect_leave_the_script_alone() {
    let gitea = Case::default();
    for (name, case) in [
        (
            "gitea-shared-one",
            Case {
                isolation: IsolationMode::Off,
                ..gitea.clone()
            },
        ),
        (
            "gitea-shared-one",
            Case {
                runners: 0,
                ..gitea.clone()
            },
        ),
        // Only a runner user can have sudo.
        (
            "gitea-shared-one",
            Case {
                sudo: true,
                ..gitea.clone()
            },
        ),
        // The pool's labels win over the account's.
        (
            "gitea-shared-one",
            Case {
                labels: strings(&["other"]),
                pool_labels: Some(gitea.labels.clone()),
                ..gitea.clone()
            },
        ),
        // GiteaCredentialTests.testTheHiddenStartKeepsOneRunner
        (
            "gitea-strict",
            Case {
                isolation: IsolationMode::Strict,
                runners: 3,
                sudo: true,
                sandbox: true,
                ..gitea.clone()
            },
        ),
    ] {
        assert_golden(name, &case.script());
    }
}

#[test]
fn the_machine_itself_has_no_script() {
    let guest = RegistrationGuest::Host;
    for &forge in ForgeId::ALL {
        let case = Case {
            forge,
            ..Case::gitlab()
        };
        let expected = Some(BootstrapError::NotPorted { forge, guest });
        assert_eq!(case.build(guest).err(), expected, "{forge:?}");
    }
}

// GiteaCredentialTests.testTheBakeBuildsANonDumpableRunnerFromAPinnedCommit
#[test]
fn an_image_gets_the_scripts_swift_builds() {
    let newer = RunnerVersion::new("9.9.9-rc.1").unwrap();
    let github = RunnerVersion::new("2.337.0").unwrap();
    let gitlab = RunnerVersion::new("19.4.1").unwrap();
    let buildkite = RunnerVersion::new("4.0.9").unwrap();
    let azure = RunnerVersion::new("4.273.0").unwrap();
    for (name, script) in [
        ("image-prerequisites", container::image_prerequisites_script()),
        ("image-docker", container::image_docker_script()),
        (
            "image-gitea-runner-arm64",
            gitea_runner_install_script(&RunnerVersion::PINNED_GITEA, LinuxPlatform::Arm64),
        ),
        (
            "image-gitea-runner-newer-amd64",
            gitea_runner_install_script(&newer, LinuxPlatform::Amd64),
        ),
        (
            "image-github-runner-arm64",
            github_runner_install_script(&github, LinuxPlatform::Arm64),
        ),
        (
            "image-github-runner-amd64",
            github_runner_install_script(&github, LinuxPlatform::Amd64),
        ),
        (
            "image-gitlab-runner-arm64",
            gitlab_runner_install_script(&gitlab, LinuxPlatform::Arm64),
        ),
        (
            "image-gitlab-runner-amd64",
            gitlab_runner_install_script(&gitlab, LinuxPlatform::Amd64),
        ),
        (
            "image-buildkite-agent-arm64",
            buildkite_agent_install_script(&buildkite, LinuxPlatform::Arm64),
        ),
        (
            "image-buildkite-agent-amd64",
            buildkite_agent_install_script(&buildkite, LinuxPlatform::Amd64),
        ),
        (
            "image-azure-agent-arm64",
            azure_agent_install_script(&azure, LinuxPlatform::Arm64),
        ),
        (
            "image-azure-agent-amd64",
            azure_agent_install_script(&azure, LinuxPlatform::Amd64),
        ),
        (
            "image-bitbucket-runner-arm64",
            bitbucket_runner_install_script(LinuxPlatform::Arm64),
        ),
        (
            "image-bitbucket-runner-amd64",
            bitbucket_runner_install_script(LinuxPlatform::Amd64),
        ),
    ] {
        assert_golden(name, &script);
    }
}

// LinuxContainerCLI.registrationScript
#[test]
fn a_runtime_puts_docker_and_the_cache_before_the_registration() {
    let one = Case::default();
    let config = "{\n  \"registry-mirrors\" : [\n    \"http://192.168.64.1:5000\"\n  ]\n}";
    let script = [
        &container::docker_daemon_config(config),
        container::DOCKER_DAEMON,
        container::DOCKER_LEFTOVERS,
        container::DOCKER_BUILDER,
        &one.script(),
    ]
    .join("\n\n");
    assert_golden("docker-everything-then-gitea-shared-one", &script);

    let variables = [
        CacheVariable {
            name: "MISE_CACHE_DIR",
            subdirectory: "mise",
        },
        CacheVariable {
            name: "NPM_CONFIG_CACHE",
            subdirectory: "npm",
        },
    ];
    let two = Case { runners: 2, ..one };
    assert_golden(
        "gitea-shared-two-with-toolchains",
        &(container::cache_prefix(&variables) + &two.script()),
    );
    // Toolchains that cache nothing leave only the blank lines.
    assert_eq!(container::cache_prefix(&[]), "\n\n");
}

/// `.gitattributes` keeps a checkout on Windows from changing them.
#[test]
fn no_script_has_a_carriage_return() {
    for (name, golden) in GOLDEN {
        assert!(!golden.contains('\r'), "{name}");
    }
}
