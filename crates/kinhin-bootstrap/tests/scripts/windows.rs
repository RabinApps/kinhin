//! The scripts for Windows containers and VMs. Swift has none, so there is no golden file; on Windows they also run, in the Windows
//! PowerShell that the images have.

#[cfg(windows)]
mod powershell;

use kinhin_bootstrap::BootstrapError;
use kinhin_domain::{ForgeId, RegistrationGuest};

use crate::request::{Case, strings};

impl Case {
    fn in_windows(&self) -> Result<String, BootstrapError> {
        let script = self.build(RegistrationGuest::WindowsContainer)?;
        Ok(script.expose().clone())
    }

    fn in_vm(&self) -> Result<String, BootstrapError> {
        let script = self.build(RegistrationGuest::HyperVVm)?;
        Ok(script.expose().clone())
    }
}

#[test]
fn a_runner_registers_with_quoted_settings_in_variables() {
    let case = Case {
        token: "it's".to_owned(),
        labels: strings(&["windows", "{{token}}"]),
        ..Case::github()
    };
    let script = case.in_windows().unwrap();
    for line in [
        "$env:ACTIONS_RUNNER_INPUT_TOKEN = 'it''s'",
        "$env:ACTIONS_RUNNER_INPUT_URL = 'https://github.com/acme/web'",
        "$env:ACTIONS_RUNNER_INPUT_LABELS = 'windows,{{token}}'",
        "$env:ACTIONS_RUNNER_INPUT_NAME = 'kinhin-1'",
        "$said = & $listener configure --unattended --replace --ephemeral --work _work",
        "'runner started'",
    ] {
        assert!(script.lines().any(|own| own == line), "{line}\n{script}");
    }
    let of_a_pool = Case {
        pool_labels: Some(strings(&["big"])),
        ephemeral: false,
        ..case
    };
    let script = of_a_pool.in_windows().unwrap();
    assert!(script.contains("INPUT_LABELS = 'big'\n"), "{script}");
    assert!(script.contains("--replace --work"), "{script}");
}

#[test]
fn a_runner_of_a_scale_set_only_starts() {
    let script = Case::scale_set().in_windows().unwrap();
    assert!(
        script.contains("$env:ACTIONS_RUNNER_INPUT_JITCONFIG = 'eyJhIjoxfQ=='\n"),
        "{script}"
    );
    assert!(!script.contains("configure"), "{script}");
    let without_config = Case {
        runner_tokens: [].into(),
        ..Case::scale_set()
    };
    assert_eq!(
        without_config.in_windows(),
        Err(BootstrapError::MissingJitConfig("kinhin-1".to_owned()))
    );
}

#[test]
fn what_guests_with_windows_cannot_do_is_refused() {
    let not_ported = |forge, guest| BootstrapError::NotPorted { forge, guest };
    for (case, forge) in [(Case::default(), ForgeId::Gitea), (Case::gitlab(), ForgeId::GitLab)] {
        let container = RegistrationGuest::WindowsContainer;
        assert_eq!(case.in_windows(), Err(not_ported(forge, container)));
        assert_eq!(case.in_vm(), Err(not_ported(forge, RegistrationGuest::HyperVVm)));
    }
    let sandboxed = Case {
        sandbox: true,
        ..Case::github()
    };
    for case in [Case::two_of_a_scale_set(), sandboxed] {
        assert_eq!(case.in_windows(), Err(BootstrapError::WindowsGuestShares));
        assert_eq!(case.in_vm(), Err(BootstrapError::WindowsGuestShares));
    }
}

/// All but the start is the same. What a session starts can end with it.
#[test]
fn in_a_vm_the_runner_is_a_task() {
    for case in [Case::github(), Case::scale_set()] {
        let (container, vm) = (case.in_windows().unwrap(), case.in_vm().unwrap());
        let start = vm.find("# This script runs in a session").unwrap();
        assert!(container.starts_with(&vm[..start]), "{vm}");
        assert!(
            vm.contains("Start-ScheduledTask") && !vm.contains("Start-Process"),
            "{vm}"
        );
        assert!(container.contains("Start-Process") && !container.contains("ScheduledTask"));
    }
}
