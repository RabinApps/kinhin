//! The scripts that go into the image of a Tart VM. `shell/vm_image.rs` runs them.

use kinhin_bootstrap::RunnerVersion;
use kinhin_bootstrap::toolchains::ToolchainsInstall;
use kinhin_bootstrap::vm_image::{HARDEN_SSH, VmSystem, agent_script, prepare_script};
use kinhin_domain::{ForgeId, ToolchainsConfig};

pub const SYSTEMS: [VmSystem; 2] = [VmSystem::MacOs, VmSystem::Linux];

// TartLinuxBakeScriptTests and the installScript tests of RunnerBootstrapTests
#[test]
fn each_system_gets_its_own_agents_in_the_home_directory() {
    let version = RunnerVersion::new("9.8.7").unwrap();
    for (forge, directory, macos, linux) in [
        (
            ForgeId::GitHub,
            "actions-runner",
            "actions-runner-osx-arm64-9.8.7.tar.gz",
            "actions-runner-linux-arm64-9.8.7.tar.gz",
        ),
        (
            ForgeId::Gitea,
            "gitea-runner",
            "/v9.8.7/gitea-runner-9.8.7-darwin-arm64'",
            "/v9.8.7/gitea-runner-9.8.7-linux-arm64'",
        ),
        (
            ForgeId::GitLab,
            "gitlab-runner",
            "/v9.8.7/binaries/gitlab-runner-darwin-arm64'",
            "/v9.8.7/binaries/gitlab-runner-linux-arm64'",
        ),
        (
            ForgeId::Buildkite,
            "buildkite-agent",
            "buildkite-agent-darwin-arm64-9.8.7.tar.gz",
            "buildkite-agent-linux-arm64-9.8.7.tar.gz",
        ),
        (
            ForgeId::AzureDevOps,
            "azure-agent",
            "vsts-agent-osx-arm64-9.8.7.tar.gz",
            "vsts-agent-linux-arm64-9.8.7.tar.gz",
        ),
        (
            ForgeId::Bitbucket,
            "bitbucket-runner",
            "OpenJDK25U-jdk_aarch64_mac_hotspot_25.0.4.1_1.tar.gz",
            "OpenJDK25U-jdk_aarch64_linux_hotspot_25.0.4.1_1.tar.gz",
        ),
    ] {
        let [on_macos, on_linux] = SYSTEMS.map(|system| agent_script(forge, &version, system));
        assert!(on_macos.contains(macos) && !on_macos.contains(linux), "{on_macos}");
        assert!(on_linux.contains(linux) && !on_linux.contains(macos), "{on_linux}");
        for script in [&on_macos, &on_linux] {
            assert!(script.contains(&format!("cd \"$HOME/{directory}\"")), "{script}");
            assert!(script.contains("SHA-256 mismatch"), "{script}");
            assert!(!script.contains("{{") && !script.contains("/opt/"), "{script}");
        }
        assert!(on_linux.contains("$SUDO apt-get install"), "{on_linux}");
        assert!(
            !on_macos.contains("apt-get") && !on_macos.contains("SUDO"),
            "{on_macos}"
        );
    }
    let gitea = agent_script(ForgeId::Gitea, &version, VmSystem::Linux);
    assert_eq!(agent_script(ForgeId::Forgejo, &version, VmSystem::Linux), gitea);
}

// SSHHardeningScriptTests.testBothGuestsDisablePasswordLoginWhenPrepared
#[test]
fn both_systems_take_keys_only() {
    for system in SYSTEMS {
        let script = prepare_script(system);
        assert!(script.contains(HARDEN_SSH), "{script}");
        assert_eq!(script.contains("libatomic1"), system == VmSystem::Linux, "{script}");
        assert_eq!(script.contains("disablesleep"), system == VmSystem::MacOs, "{script}");
    }
}

// GuestOSTests
#[test]
fn the_system_is_what_uname_says() {
    for (answer, system) in [
        ("Darwin\n", Some(VmSystem::MacOs)),
        (" linux ", Some(VmSystem::Linux)),
        ("FreeBSD", None),
        ("", None),
    ] {
        assert_eq!(VmSystem::from_uname(answer), system, "{answer}");
    }
}

#[test]
fn the_toolchains_of_a_vm_are_installed_with_sudo() {
    let toolchains = ToolchainsConfig {
        specs: Some(vec!["go@1.23.4".to_owned(), "cocoapods".to_owned()]),
        brew: Some(vec!["wget".to_owned()]),
        ..ToolchainsConfig::default()
    };
    let (vm, container) = (
        ToolchainsInstall::in_vm(&toolchains),
        ToolchainsInstall::new(&toolchains),
    );
    assert_eq!(vm.skipped, container.skipped);
    assert!(vm.script.contains("$SUDO apt-get install"), "{}", vm.script);
    assert!(!container.script.contains("SUDO"), "{}", container.script);
}
