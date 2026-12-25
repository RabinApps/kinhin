//! How one tool or stack of the catalog gets into a guest that has nothing of it, for whoever times that.
//! `ToolchainBenchPlan.swift`.

use kinhin_domain::ToolchainsConfig;

use super::catalog::{self, Installer, Recipe, Stack, Tool};
use super::{RunningGuest, ToolchainsInstall};

/// Installing one entry of the catalog.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Installation {
    /// With what, for people: `mise go@1.27.2`, `brew jq`.
    pub installer: String,
    /// Installs it and then runs it.
    pub script: String,
    /// Runs it, to see that it works.
    pub check: &'static str,
    /// The Debian packages with what it links. `a|b` is one library that has another name in some releases. The script
    /// installs them too.
    pub libraries: &'static [&'static str],
    /// It builds with Ruby, and that of macOS is too old for it.
    pub needs_ruby: bool,
}

/// How the tool or stack `id` gets into `guest`. `None` for an id that the catalog does not have.
#[must_use]
pub fn installation(id: &str, guest: RunningGuest) -> Option<Installation> {
    let is_mac = guest == RunningGuest::MacVm;
    if let Some(tool) = catalog::find_tool(id) {
        let only = ToolchainsConfig {
            specs: Some(vec![id.to_owned()]),
            ..ToolchainsConfig::default()
        };
        return Some(Installation {
            installer: of_tool(tool, is_mac),
            script: script(&only, guest),
            check: tool.check,
            libraries: if is_mac { &[] } else { tool.libraries },
            needs_ruby: is_mac && matches!(tool.installer, Installer::Gem(_)),
        });
    }
    let stack = catalog::find_stack(id)?;
    let only = ToolchainsConfig {
        stacks: Some(vec![id.to_owned()]),
        ..ToolchainsConfig::default()
    };
    Some(Installation {
        installer: format!("stack: {}", of_stack(stack, is_mac)),
        script: script(&only, guest),
        check: stack.check,
        libraries: &[],
        needs_ruby: false,
    })
}

fn script(only: &ToolchainsConfig, guest: RunningGuest) -> String {
    let install = match guest {
        RunningGuest::Container => ToolchainsInstall::new(only),
        RunningGuest::LinuxVm => ToolchainsInstall::in_vm(only),
        RunningGuest::MacVm => ToolchainsInstall::in_mac(only),
    };
    install.script
}

fn of_tool(tool: &Tool, is_mac: bool) -> String {
    match tool.installer {
        Installer::MiseOrBrew(_, formula) | Installer::AptOrBrew(_, formula) if is_mac => format!("brew {formula}"),
        Installer::Mise(spec) | Installer::MiseOrBrew(spec, _) => format!("mise {spec}"),
        Installer::AptOrBrew(package, _) => format!("apt {package}"),
        Installer::Npm(package) => format!("npm {package}"),
        Installer::Gem(name) => format!("gem {name}"),
        Installer::Release(repository) => format!("release {repository}"),
    }
}

const fn of_stack(stack: &Stack, is_mac: bool) -> &'static str {
    match (stack.recipe, is_mac) {
        (Recipe::Flutter, true) => "brew+steps",
        (Recipe::Flutter, false) => "apt+steps",
        (Recipe::Npm(_), _) => "npm",
        (Recipe::ReactNative, true) => "brew+mise",
        (Recipe::ReactNative, false) => "none",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn found(id: &str, guest: RunningGuest) -> Installation {
        installation(id, guest).unwrap()
    }

    // ToolchainBenchTests: the installer of each kind.
    #[test]
    fn each_kind_of_installer_has_its_name_on_each_system() {
        for (id, linux, mac) in [
            ("node", "mise node@", "mise node@"),
            ("dotnet", "apt dotnet-sdk-10.0", "brew dotnet-sdk"),
            ("awscli", "mise awscli@latest", "brew awscli"),
            ("trimtest", "release RabinApps/trimtest", "release RabinApps/trimtest"),
            ("typescript", "npm typescript", "npm typescript"),
            ("fastlane", "gem fastlane", "gem fastlane"),
            ("flutter", "stack: apt+steps", "stack: brew+steps"),
            ("vercel", "stack: npm", "stack: npm"),
            ("react-native", "stack: none", "stack: brew+mise"),
        ] {
            let on_linux = found(id, RunningGuest::Container).installer;
            assert!(on_linux.starts_with(linux), "{on_linux}");
            assert_eq!(on_linux, found(id, RunningGuest::LinuxVm).installer);
            let on_mac = found(id, RunningGuest::MacVm).installer;
            assert!(on_mac.starts_with(mac), "{on_mac}");
        }
        assert_eq!(installation("nope", RunningGuest::MacVm), None);
    }

    #[test]
    fn every_tool_of_the_catalog_says_how_it_is_installed() {
        let kinds = ["mise ", "npm ", "gem ", "apt ", "brew ", "release "];
        for tool in catalog::TOOLS {
            for guest in [RunningGuest::Container, RunningGuest::MacVm] {
                let installation = found(tool.id, guest);
                let is_known = kinds.iter().any(|kind| installation.installer.starts_with(kind));
                assert!(is_known, "{}", tool.id);
                assert_eq!(installation.check, tool.check);
            }
        }
    }

    #[test]
    fn a_guest_gets_the_script_of_its_kind() {
        let (container, vm) = (found("gh", RunningGuest::Container), found("gh", RunningGuest::LinuxVm));
        assert!(!container.script.contains("$SUDO") && vm.script.contains("SUDO"));
        assert!(found("swift", RunningGuest::MacVm).libraries.is_empty());
        assert!(!found("swift", RunningGuest::Container).libraries.is_empty());
        assert!(found("fastlane", RunningGuest::MacVm).needs_ruby);
        assert!(!found("fastlane", RunningGuest::Container).needs_ruby);
    }
}
