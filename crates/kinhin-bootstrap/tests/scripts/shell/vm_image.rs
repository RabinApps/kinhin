//! The scripts for the image of a VM, in a real shell. `sudo` is a stand-in that notes what it was asked for.

use std::collections::BTreeMap;

use kinhin_bootstrap::vm_image::{
    HARDEN_SSH, VmSystem, agent_script, prepare_script, toolchain_helper_script, trust_key_script, user_script,
};
use kinhin_bootstrap::{RunnerVersion, vm};

use super::*;
use crate::vm_image::SYSTEMS;

const KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExample kinhin-guest";

/// Every script, with a name for messages.
fn all_scripts() -> Vec<(String, String)> {
    let version = RunnerVersion::new("9.8.7").unwrap();
    let mut scripts = vec![
        ("helper".to_owned(), toolchain_helper_script()),
        ("key".to_owned(), trust_key_script("admin", KEY)),
        ("user".to_owned(), user_script("echo 'it''s'\n")),
    ];
    for system in SYSTEMS {
        scripts.push((format!("prepare {system:?}"), prepare_script(system)));
        for &forge in ForgeId::ALL {
            let script = agent_script(forge, &version, system);
            scripts.push((format!("{forge:?} {system:?}"), script));
        }
    }
    scripts
}

/// Gives the file with the last part of the address, or prints it.
const CURL: &str = r#"
while [ $# -gt 0 ]; do
  case "$1" in -o) out="$2"; shift ;; https://*) url="$1" ;; esac
  shift
done
echo "$url" >> "$KH_ROOT/urls"
if [ -n "${out:-}" ]; then cp "$KH_ROOT/served/${url##*/}" "$out"; else cat "$KH_ROOT/served/${url##*/}"; fi"#;
const SUDO: &str = r#"
[ "$1" != -n ] || shift
echo "$*" >> "$KH_ROOT/sudo"
KH_SUDO=yes exec "$@""#;
const SSHD: &str = r#"
case "$1" in
  -t) [ -z "${KH_REFUSES:-}" ] || { echo "bad option" >&2; exit 1; } ;;
  -T) echo "port 22"; echo "passwordauthentication ${KH_PASSWORDS:-no}" ;;
esac"#;

/// A VM whose commands are those of this machine but for the ones that would change it.
struct Vm {
    root: TempDir,
}

impl Vm {
    fn new() -> Self {
        let vm = Self {
            root: tempfile::tempdir().unwrap(),
        };
        for folder in ["bin", "home", "served", "tmp"] {
            fs::create_dir(vm.path(folder)).unwrap();
        }
        for (name, body) in [
            ("curl", CURL),
            ("sudo", SUDO),
            ("sshd", SSHD),
            ("apt-get", ""),
            ("dpkg-query", ""),
            ("pmset", ""),
            ("systemsetup", ""),
            ("systemctl", ""),
            ("uname", "echo Linux"),
            ("id", "echo 501"),
        ] {
            vm.program(&format!("bin/{name}"), body);
        }
        vm
    }

    fn path(&self, name: &str) -> PathBuf {
        self.root.path().join(name)
    }

    fn program(&self, name: &str, body: &str) {
        let path = self.path(name);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, format!("#!/bin/bash\n{body}\n")).unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }

    fn read(&self, name: &str) -> String {
        fs::read_to_string(self.path(name)).unwrap_or_default()
    }

    /// What `curl` finds under `name`: an archive of the folder `content`. Returns its digest.
    fn serve_archive(&self, content: &str, name: &str) -> String {
        let archive = self.path("served").join(name);
        let mut tar = Command::new("tar");
        tar.arg("czf").arg(&archive).arg("-C").arg(self.path(content)).arg(".");
        assert!(tar.status().unwrap().success(), "{name}");
        digest(&archive)
    }

    fn run(&self, script: &str, variables: &[(&str, &str)]) -> Output {
        let root = self.root.path().display();
        let script = script
            .replace("/etc/ssh/", &format!("{root}/ssh/"))
            .replace("/run/sshd", &format!("{root}/run-sshd"))
            .replace("/usr/local/bin", &format!("{root}/local/bin"))
            .replace("/tmp/kinhin", &format!("{root}/tmp/kinhin"));
        let mut bash = Command::new("/bin/bash");
        bash.arg("-s")
            .env_clear()
            .env("PATH", format!("{root}/bin:/usr/bin:/bin"))
            .env("HOME", self.path("home"))
            .env("KH_ROOT", self.root.path())
            .envs(variables.iter().copied())
            .current_dir(self.path("home"));
        run(&mut bash, &script)
    }

    #[track_caller]
    fn succeeds(&self, script: &str) -> String {
        let output = self.run(script, &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        String::from_utf8(output.stdout).unwrap()
    }
}

fn digest(file: &Path) -> String {
    let script =
        "if command -v sha256sum >/dev/null; then sha256sum \"$1\"; else shasum -a 256 \"$1\"; fi | cut -d' ' -f1";
    let output = Command::new("/bin/bash").args(["-c", script, "sh"]).arg(file).output();
    String::from_utf8(output.unwrap().stdout).unwrap().trim().to_owned()
}

fn version() -> RunnerVersion {
    RunnerVersion::new("5.279.0").unwrap()
}

// SSHHardeningScriptTests.testScriptIsValidBash, TartLinuxBakeScriptTests.testScriptsAreValidShell
#[test]
fn every_script_for_an_image_is_valid_bash() {
    for (name, script) in all_scripts() {
        let output = run(Command::new("bash").arg("-n"), &script);
        assert!(output.status.success(), "{name}: {}", stderr(&output));
    }
}

const DROP_IN: &str = "ssh/sshd_config.d/000-kinhin-hardening.conf";

// SSHHardeningScriptTests.testWritesTheDropInAndSucceedsWhenSshdAcceptsIt
#[test]
fn a_prepared_vm_takes_no_password() {
    for system in [VmSystem::MacOs, VmSystem::Linux] {
        let vm = Vm::new();
        vm.succeeds(&prepare_script(system));
        let written = vm.read(DROP_IN);
        for line in [
            "PasswordAuthentication no\n",
            "KbdInteractiveAuthentication no\n",
            "AuthenticationMethods publickey\n",
        ] {
            assert!(written.contains(line), "{written}");
        }
        let has_sleep = vm.read("sudo").contains("pmset -a disablesleep 1\n");
        assert_eq!(has_sleep, system == VmSystem::MacOs);
    }
}

// SSHHardeningScriptTests.testFailsAndRemovesTheDropInWhenSshdRejectsTheConfig and testFailsClosedWhenSshdIgnoresTheDropIn
#[test]
fn a_vm_that_still_takes_one_is_an_error() {
    for (variable, says, is_there) in [
        (
            ("KH_REFUSES", "yes"),
            "sshd rejected the hardening config; removed it: bad option",
            false,
        ),
        (
            ("KH_PASSWORDS", "yes"),
            "SSH password login is still on (sshd -T: passwordauthentication yes )",
            true,
        ),
    ] {
        let vm = Vm::new();
        let output = vm.run(HARDEN_SSH, &[variable]);
        assert_eq!(output.status.code(), Some(1));
        assert!(stderr(&output).contains(says), "{}", stderr(&output));
        assert_eq!(vm.path(DROP_IN).exists(), is_there);
    }
}

// GuestSSHKeyTests.testInstallScriptIsIdempotentAndQuotesTheKey
#[test]
fn a_key_is_trusted_once() {
    let vm = Vm::new();
    let script = trust_key_script("admin", KEY).replace("~admin", "~");
    vm.succeeds(&script);
    vm.succeeds(&script);
    assert_eq!(vm.read("home/.ssh/authorized_keys"), format!("{KEY}\n"));
    let mode = |name: &str| fs::metadata(vm.path(name)).unwrap().permissions().mode() & 0o777;
    assert_eq!((mode("home/.ssh"), mode("home/.ssh/authorized_keys")), (0o700, 0o600));
}

/// What `curl` serves of the agent of Azure Pipelines, whose script for the libraries wants to be root.
fn azure(vm: &Vm) {
    vm.program("agent/config.sh", "");
    let libraries =
        "[ \"${KH_SUDO:-}\" = yes ] || { echo 'need sudo' >&2; exit 1; }; echo libraries >> \"$KH_ROOT/log\"";
    vm.program("agent/bin/installdependencies.sh", libraries);
    let listener = "echo \"listener $*\" >> \"$KH_ROOT/log\"; exit \"${KH_LISTENER:-0}\"";
    vm.program("agent/bin/Agent.Listener", listener);
    let archive = "vsts-agent-linux-arm64-5.279.0.tar.gz";
    let digest = vm.serve_archive("agent", archive);
    let notes = format!("| Linux ARM64 | [{archive}](https://x/{archive}) | {digest} |");
    fs::write(vm.path("served/v5.279.0"), notes).unwrap();
}

// TartLinuxBakeScriptTests.testAzureAgentBakeRunsItsDependencyInstallerPrivilegedAndSmokeTestsTheAgent
#[test]
fn an_agent_gets_its_libraries_as_root_and_is_tried() {
    let script = agent_script(ForgeId::AzureDevOps, &version(), VmSystem::Linux);
    let vm = Vm::new();
    azure(&vm);
    assert_eq!(vm.succeeds(&script), "azure-agent v5.279.0 installed\n");
    assert_eq!(vm.read("log"), "libraries\nlistener --version\n");
    assert!(!vm.path("home/azure-agent/agent.tar.gz").exists());
    // The image has it now, so nothing is downloaded again.
    let before = vm.read("urls");
    vm.succeeds(&script);
    assert_eq!(vm.read("urls"), before);

    let vm = Vm::new();
    azure(&vm);
    let output = vm.run(&script, &[("KH_LISTENER", "7")]);
    assert_eq!(output.status.code(), Some(7), "{}", stderr(&output));
}

// Swift runs the script of GitHub's runner for libraries as the ordinary user, which ends it with an error.
#[test]
fn githubs_runner_asks_for_libraries_on_linux_only() {
    for (system, platform, sudo) in [
        (VmSystem::MacOs, "osx-arm64", ""),
        (VmSystem::Linux, "linux-arm64", "true\n./bin/installdependencies.sh\n"),
    ] {
        let vm = Vm::new();
        vm.program("agent/config.sh", "");
        vm.program("agent/bin/installdependencies.sh", "[ \"${KH_SUDO:-}\" = yes ]");
        let digest = vm.serve_archive("agent", &format!("actions-runner-{platform}-5.279.0.tar.gz"));
        let notes = format!("<!-- BEGIN SHA {platform} -->{digest}<!-- END SHA {platform} -->");
        fs::write(vm.path("served/v5.279.0"), notes).unwrap();
        // Nothing is missing here, so `apt-get` is not needed.
        fs::write(vm.path("ca-certificates.crt"), "").unwrap();
        let certificates = vm.path("ca-certificates.crt").display().to_string();
        let script = agent_script(ForgeId::GitHub, &version(), system);
        let said = vm.succeeds(&script.replace("/etc/ssl/certs/ca-certificates.crt", &certificates));
        assert_eq!(said, "actions-runner v5.279.0 installed\n");
        assert_eq!(vm.read("sudo"), sudo);
        assert!(vm.path("home/actions-runner/config.sh").exists());
    }
}

// TartLinuxBakeScriptTests.testEveryScriptKeepsTheSHA256Verification
#[test]
fn a_changed_download_is_not_installed() {
    let digests = BTreeMap::from([
        ("right", None),
        ("wrong", Some("0".repeat(64))),
        ("none", Some(String::new())),
    ]);
    for (name, wrong) in digests {
        let vm = Vm::new();
        vm.program("served/gitlab-runner-darwin-arm64", "echo \"runner $*\"");
        let digest = wrong.unwrap_or_else(|| digest(&vm.path("served/gitlab-runner-darwin-arm64")));
        let list = format!("{digest}\t*binaries/gitlab-runner-darwin-arm64\n");
        fs::write(vm.path("served/release.sha256"), list).unwrap();
        let output = vm.run(&agent_script(ForgeId::GitLab, &version(), VmSystem::MacOs), &[]);
        assert_eq!(output.status.success(), name == "right", "{name}: {}", stderr(&output));
        assert_eq!(vm.path("home/gitlab-runner/gitlab-runner").exists(), name == "right");
    }
}

#[test]
fn bitbuckets_runner_starts_with_its_own_java() {
    for (system, folder, java) in [
        (VmSystem::MacOs, "aarch64_mac", "Contents/Home/bin/java"),
        (VmSystem::Linux, "aarch64_linux", "bin/java"),
    ] {
        let vm = Vm::new();
        vm.program(&format!("jdk/release/{java}"), "echo \"java of $JAVA_HOME\"");
        let archive = format!("OpenJDK25U-jdk_{folder}_hotspot_25.0.4.1_1.tar.gz");
        let mut tar = Command::new("tar");
        tar.arg("czf").arg(vm.path("served").join(&archive));
        assert!(
            tar.arg("-C")
                .arg(vm.path("jdk"))
                .arg("release")
                .status()
                .unwrap()
                .success()
        );
        let digest = digest(&vm.path("served").join(&archive));
        fs::write(
            vm.path("served").join(format!("{archive}.sha256.txt")),
            format!("{digest}  x\n"),
        )
        .unwrap();
        // The archive of the runner has one digest only, so it is there already.
        vm.program("home/bitbucket-runner/bin/start.sh", "exec java");
        vm.succeeds(&agent_script(ForgeId::Bitbucket, &version(), system));
        let started = vm.succeeds("\"$HOME/bitbucket-runner/runner.sh\"");
        let home = java.strip_suffix("bin/java").unwrap().trim_end_matches('/');
        assert!(started.trim_end().trim_end_matches('/').ends_with(home), "{started}");
        assert!(started.contains("bitbucket-runner/jdk"), "{started}");
    }
}

#[test]
fn the_users_script_runs_as_it_is_and_leaves_nothing() {
    let vm = Vm::new();
    let text = "#!/bin/sh\necho \"$0 it's $HOME\" 'and `this`'\ncat\nexit 4\n";
    let output = vm.run(&user_script(text), &[]);
    assert_eq!(output.status.code(), Some(4), "{}", stderr(&output));
    let said = String::from_utf8(output.stdout).unwrap();
    let home = vm.path("home").display().to_string();
    assert!(said.contains("/tmp/kinhin-provision."), "{said}");
    assert!(said.ends_with(&format!("it's {home} and `this`\n")), "{said}");
    assert_eq!(fs::read_dir(vm.path("tmp")).unwrap().count(), 0);
    assert!(
        user_script(text).starts_with(vm::LOGIN_PATH),
        "the login path comes first"
    );
}

#[test]
fn the_toolchain_command_is_installed_as_root() {
    let vm = Vm::new();
    vm.succeeds(&toolchain_helper_script());
    assert_eq!(vm.read("sudo"), "bash -s\n");
    let output = Command::new("/bin/bash")
        .arg(vm.path("local/bin/kinhin-toolchain"))
        .arg("list")
        .output();
    assert!(
        String::from_utf8(output.unwrap().stdout).unwrap().contains("node"),
        "the list has node"
    );
}
