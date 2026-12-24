//! Whole scripts against the golden files.

use kinhin_bootstrap::container::{self, CacheVariable};
use kinhin_bootstrap::{BootstrapError, RunnerVersion, gitea_runner_install_script, github_runner_install_script};
use kinhin_domain::{ForgeId, ForgeRegistration, IsolationMode, LinuxPlatform, RegistrationGuest};

use crate::request::{Case, strings};

macro_rules! golden {
    ($($name:literal),* $(,)?) => {
        /// Every golden file, by name.
        pub const GOLDEN: &[(&str, &str)] = &[$(($name, include_str!(concat!("../golden/", $name, ".sh")))),*];
    };
}

golden![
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
    "github-lasting-one",
    "github-sandbox-one",
    "github-shared-one",
    "github-shared-one-hostile-values",
    "github-shared-two",
    "github-shared-two-hostile-values",
    "image-docker",
    "image-gitea-runner-arm64",
    "image-gitea-runner-newer-amd64",
    "image-github-runner-amd64",
    "image-github-runner-arm64",
    "image-prerequisites",
];

/// Compares every byte, and names the first line that differs instead of printing both scripts.
#[track_caller]
fn assert_golden(name: &str, script: &str) {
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

#[test]
fn a_scale_set_is_refused() {
    let case = Case {
        registration: ForgeRegistration::JitConfig,
        ..Case::github()
    };
    let guest = RegistrationGuest::LinuxContainer;
    let forge = ForgeId::GitHub;
    assert_eq!(
        case.build(guest).err(),
        Some(BootstrapError::NotPorted { forge, guest })
    );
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
fn a_registration_that_is_not_ported_is_refused() {
    let guests = [
        RegistrationGuest::TartVm,
        RegistrationGuest::LinuxContainer,
        RegistrationGuest::Host,
    ];
    for &forge in ForgeId::ALL {
        for guest in guests {
            let case = Case {
                forge,
                ..Case::default()
            };
            let is_ported = matches!(forge, ForgeId::Gitea | ForgeId::Forgejo | ForgeId::GitHub) && guest == guests[1];
            let expected = (!is_ported).then_some(BootstrapError::NotPorted { forge, guest });
            assert_eq!(case.build(guest).err(), expected, "{forge:?} {guest:?}");
        }
    }
}

// GiteaCredentialTests.testTheBakeBuildsANonDumpableRunnerFromAPinnedCommit
#[test]
fn an_image_gets_the_scripts_swift_builds() {
    let newer = RunnerVersion::new("9.9.9-rc.1").unwrap();
    let github = RunnerVersion::new("2.337.0").unwrap();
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
