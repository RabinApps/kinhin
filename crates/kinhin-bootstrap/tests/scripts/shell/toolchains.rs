//! The script that installs toolchains in a VM with macOS, in a real shell. Its programs are stand-ins that note their
//! arguments.

use kinhin_bootstrap::toolchains::{RunningGuest, ToolchainsInstall, running_install_script, vm_cache_prefix};
use kinhin_domain::ToolchainsConfig;

use super::*;

/// Runs the script for these tools. `wget` is there already, and `broken` is the program that fails. Returns what the
/// programs were asked for.
fn install(specs: &[&str], brew: &[&str], broken: &str) -> (Output, String) {
    let list = |values: &[&str]| Some(values.iter().map(|value| (*value).to_owned()).collect());
    let toolchains = ToolchainsConfig {
        specs: list(specs),
        brew: list(brew),
        ..ToolchainsConfig::default()
    };
    // The path of a VM's Homebrew would be before the stand-ins on a Mac.
    let script = ToolchainsInstall::in_mac(&toolchains)
        .script
        .replace("/opt/homebrew/", "/nowhere/");
    let root = tempfile::tempdir().unwrap();
    for program in ["brew", "mise", "npm", "corepack", "node", "pnpm"] {
        let path = root.path().join(program);
        let text = format!(
            "#!/bin/bash\necho \"{program} $*\" >> \"$KH_ROOT/calls\"\n\
             case \"{program} $*\" in \"{broken}\"*|'brew list --versions it'*|'npm ls'*) exit 1 ;; esac\n"
        );
        fs::write(&path, text).unwrap();
        fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
    }
    let mut bash = Command::new("/bin/bash");
    bash.arg("-s")
        .env_clear()
        .env("PATH", format!("{}:/usr/bin:/bin", root.path().display()))
        .env("HOME", root.path())
        .env("KH_ROOT", root.path());
    let output = run(&mut bash, &script);
    (
        output,
        fs::read_to_string(root.path().join("calls")).unwrap_or_default(),
    )
}

#[test]
fn only_what_is_missing_is_installed() {
    let (output, calls) = install(&["node@22", "pnpm@9"], &["wget", "it's; $(id)"], "nothing");
    assert!(output.status.success(), "{}", stderr(&output));
    let expected = "brew list --versions wget\nbrew list --versions it's; $(id)\nbrew install it's; $(id)\n\
                    mise use --global node@22\nnpm ls -g --depth=0 pnpm@9\nnpm install -g pnpm@9\ncorepack enable\n\
                    node --version\nnpm --version\npnpm --version\n";
    assert_eq!(calls, expected);
}

#[test]
fn a_tool_that_cannot_be_installed_or_does_not_run_fails_the_script() {
    for broken in [
        "brew install",
        "mise use",
        "npm install",
        "node --version",
        "pnpm --version",
    ] {
        let (output, calls) = install(&["node", "pnpm"], &["it"], broken);
        assert_eq!(output.status.code(), Some(1), "{broken}: {calls}");
        assert!(calls.contains(broken), "{broken}: {calls}");
    }
}

/// Runs the part that finds the cache, in a VM with `system` that has the share when `is_mounted`. Returns where npm keeps
/// what it downloads.
fn cache(system: &str, is_mounted: bool) -> String {
    let toolchains = ToolchainsConfig {
        specs: Some(vec!["node".to_owned()]),
        ..ToolchainsConfig::default()
    };
    let root = tempfile::tempdir().unwrap();
    let place = |name: &str| root.path().join(name).display().to_string();
    let script = vm_cache_prefix(&toolchains)
        .replace("/mnt/shared", &place("mnt"))
        .replace("/Volumes/My Shared Files", &place("My Shared Files"))
        .replace("/var/kinhin-cache", &place("link"));
    let uname = format!("echo {system}");
    let mount = if is_mounted {
        "test \"$*\" = \"-t virtiofs com.apple.virtio-fs.automount $KH_ROOT/mnt\" && mkdir \"$4/kinhin-cache\""
    } else {
        "exit 1"
    };
    for (program, text) in [
        ("uname", uname.as_str()),
        ("mountpoint", "exit 1"),
        ("mount", mount),
        ("id", "echo 0"),
    ] {
        let path = root.path().join(program);
        fs::write(&path, format!("#!/bin/bash\n{text}\n")).unwrap();
        fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
    }
    if is_mounted {
        fs::create_dir_all(root.path().join("My Shared Files/kinhin-cache")).unwrap();
    }
    let mut bash = Command::new("/bin/bash");
    bash.arg("-s")
        .env_clear()
        .env("PATH", format!("{}:/usr/bin:/bin", root.path().display()))
        .env("KH_ROOT", root.path());
    let output = run(
        &mut bash,
        &format!("set -euo pipefail\n{script}\necho \"at ${{NPM_CONFIG_CACHE:-none}}\""),
    );
    assert!(output.status.success(), "{}", stderr(&output));
    let said = String::from_utf8(output.stdout).unwrap();
    let place = said.lines().last().unwrap().strip_prefix("at ").unwrap();
    assert_eq!(fs::metadata(place).is_ok(), is_mounted, "{said}");
    place.replace(&root.path().display().to_string(), "")
}

#[test]
fn a_vm_uses_the_cache_that_it_finds() {
    assert_eq!(cache("Darwin", true), "/My Shared Files/kinhin-cache/npm");
    assert_eq!(cache("Linux", true), "/link/npm");
    for system in ["Darwin", "Linux"] {
        assert_eq!(cache(system, false), "none");
    }
}

#[test]
fn the_script_for_running_guests_is_valid_bash() {
    let toolchains = ToolchainsConfig {
        specs: Some(vec!["node@22".to_owned(), "pnpm".to_owned(), "fastlane".to_owned()]),
        ..ToolchainsConfig::default()
    };
    for guest in [RunningGuest::Container, RunningGuest::LinuxVm, RunningGuest::MacVm] {
        let script = running_install_script(guest, &toolchains);
        let output = run(Command::new("bash").arg("-n"), &script);
        assert!(output.status.success(), "{guest:?}: {}", stderr(&output));
    }
}
