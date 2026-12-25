//! `ToolchainAddTests`, the parts about the script.

use kinhin_domain::ToolchainsConfig;

use super::{RunningGuest, ToolchainsInstall, running_install_script};

fn specs(specs: &[&str]) -> ToolchainsConfig {
    ToolchainsConfig {
        specs: Some(specs.iter().map(|spec| (*spec).to_owned()).collect()),
        ..ToolchainsConfig::default()
    }
}

/// The part of the runner user that has this number.
fn user_part(script: &str, index: usize) -> &str {
    let start = script.find(&format!("if id -u kinhin-r{index} >")).unwrap();
    let rest = &script[start..];
    &rest[..rest.find("\nfi\n\nif id -u").unwrap_or(rest.len())]
}

#[test]
fn the_owner_installs_first_and_then_each_runner_user() {
    let tools = specs(&["node@22", "pnpm", "fastlane"]);
    for (guest, owner, has_gems) in [
        (RunningGuest::Container, ToolchainsInstall::new(&tools), false),
        (RunningGuest::LinuxVm, ToolchainsInstall::in_vm(&tools), false),
        (RunningGuest::MacVm, ToolchainsInstall::in_mac(&tools), true),
    ] {
        let script = running_install_script(guest, &tools);
        let start = format!("{{\n{}\n\n", owner.script);
        assert!(script.starts_with(&start), "{guest:?}: {script}");
        assert!(script.ends_with("\nfi\n} </dev/null\n"), "{guest:?}: {script}");
        for index in 1..=8 {
            let part = user_part(&script, index);
            let install = format!("kinhin_as kinhin-r{index} bash -s <<'KINHIN_USER_TOOLCHAINS'\n{{\ncd \"$HOME\"\n");
            assert!(part.contains(&install), "{guest:?}: {part}");
            assert!(part.contains("mise use --global 'node@22'"), "{guest:?}: {part}");
            assert!(part.contains("npm install -g 'pnpm'"), "{guest:?}: {part}");
            assert_eq!(
                part.contains("gem install --user-install"),
                has_gems,
                "{guest:?}: {part}"
            );
            assert!(!part.contains("apt-get"), "{guest:?}: {part}");
        }
        assert!(!script.contains("kinhin-r9"), "{guest:?}: {script}");
    }
}

#[test]
fn homebrew_is_only_for_the_user_that_it_belongs_to() {
    let script = running_install_script(RunningGuest::MacVm, &specs(&["php"]));
    assert_eq!(script.matches("brew install").count(), 1, "{script}");
    assert!(!script.contains("KINHIN_USER_TOOLCHAINS"), "{script}");
    assert!(user_part(&script, 8).contains("kinhin_copy_private"), "{script}");
}
