//! The programs that the sandbox needs. `SandboxRequirements.swift`.

use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{HostArch, HostOs};
use serde_json::Value;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::own_user::environment;
use super::{HELPER_NAME, Sandbox, text};
use crate::tasks::SandboxProblem;

/// The one version of `srt` whose settings were tried. The next one can change what they mean.
pub const SRT_VERSION: &str = "0.0.83";
/// The oldest Node that it runs with.
pub const MINIMUM_NODE: &str = "22.12";
/// Installs what the sandbox needs where the sandbox users of a Mac can reach it. Every path is written out: a Homebrew or npm
/// in the home of a person would put it out of reach.
pub const USERS_TOOLS: &str = "/opt/homebrew/bin/brew install node ripgrep && PATH=\"/opt/homebrew/bin:$PATH\" \
                               /opt/homebrew/bin/npm install -g --prefix /opt/homebrew \
                               @anthropic-ai/sandbox-runtime@0.0.83";
/// Installs or repairs the sandbox users of a Mac.
pub const INSTALL_USERS: &str = r#"sudo "$(command -v kinhin)" sandbox setup"#;
/// How long a program may take to tell its version.
const ANSWER: Duration = Duration::from_secs(20);
/// A manifest is no larger.
const MANIFEST: u64 = 1024 * 1024;

/// The command that installs what the sandbox needs on `os`.
///
/// The Node of a distribution is often too old, as in Ubuntu 24.04, so the command for Linux does not install it.
#[must_use]
pub const fn install_command(os: HostOs) -> &'static str {
    match os {
        HostOs::MacOs => "brew install node ripgrep && npm install -g @anthropic-ai/sandbox-runtime@0.0.83",
        HostOs::Linux | HostOs::Windows => {
            "sudo apt-get install -y bubblewrap socat ripgrep && sudo npm install -g @anthropic-ai/sandbox-runtime@0.0.83"
        }
    }
}

/// One thing that the sandbox needs, and whether it is there.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Check {
    /// Its name.
    pub name: &'static str,
    /// Whether it can be used.
    pub is_ok: bool,
    /// Its version, or why it cannot be used.
    pub detail: String,
    /// The oldest version that works, where that is known.
    pub minimum: Option<&'static str>,
}

/// The checks that [`install_command`] can help with.
const INSTALLABLE: [&str; 6] = ["node", "ripgrep", "srt", "bubblewrap", "socat", "seccomp"];

impl Check {
    /// Whether it fails because something has to be installed, which [`install_command`] does.
    #[must_use]
    pub fn needs_install(&self) -> bool {
        !self.is_ok && INSTALLABLE.contains(&self.name)
    }

    pub(super) fn new(name: &'static str, found: Result<String, String>) -> Self {
        let is_ok = found.is_ok();
        let (Ok(detail) | Err(detail)) = found;
        Self {
            name,
            is_ok,
            detail,
            minimum: None,
        }
    }
}

/// The programs of the sandbox.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Tools {
    /// Node.
    pub node: PathBuf,
    /// `rg`.
    pub ripgrep: PathBuf,
    /// `srt`.
    pub srt: PathBuf,
    /// Those that only Linux needs. A Mac has Seatbelt.
    pub linux: Option<LinuxTools>,
}

/// The programs that only Linux needs.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LinuxTools {
    /// `bwrap`.
    pub bubblewrap: PathBuf,
    /// `socat`.
    pub socat: PathBuf,
}

impl Tools {
    /// Those that run in the sandbox too, or have to be found there.
    pub(crate) fn programs(&self) -> Vec<&Path> {
        let socat = self.linux.iter().map(|linux| &linux.socat);
        let programs = [&self.node, &self.ripgrep, &self.srt].into_iter().chain(socat);
        programs.map(PathBuf::as_path).collect()
    }
}

/// What the disk tells. Nothing, when nobody could look.
#[derive(Default)]
struct Found {
    node: Option<PathBuf>,
    ripgrep: Option<PathBuf>,
    srt: Option<PathBuf>,
    bubblewrap: Option<PathBuf>,
    socat: Option<PathBuf>,
    has_seatbelt: bool,
    /// The npm package of `srt`.
    package: Option<PathBuf>,
    version: Option<String>,
    /// The program that keeps a run from Unix sockets and namespaces.
    seccomp: PathBuf,
    has_seccomp: bool,
    is_root: bool,
}

impl Sandbox {
    /// Looks at everything that the sandbox needs here. The programs are given when all of it can be used. It starts each of
    /// them, which takes about a tenth of a second.
    pub async fn requirements(&self) -> (Vec<Check>, Option<Tools>) {
        if self.system == HostOs::Windows {
            let text = "Windows has no sandbox for tasks".to_owned();
            return (vec![Check::new("system", Err(text))], None);
        }
        let sandbox = self.clone();
        let found = spawn_blocking(move || sandbox.look()).await.unwrap_or_default();
        let mut checks = vec![
            Check {
                minimum: Some(MINIMUM_NODE),
                ..Check::new("node", self.node(found.node.as_deref()).await)
            },
            Check::new("ripgrep", self.version(found.ripgrep.as_deref(), "--version").await),
            Check::new("srt", srt_version(&found)),
        ];
        if self.system == HostOs::MacOs {
            let seatbelt = found.has_seatbelt.then(|| "installed".to_owned());
            checks.push(Check::new("sandbox-exec", seatbelt.ok_or("not on this Mac".to_owned())));
            let helper = self.mac.helper.ping().await;
            checks.push(Check::new(HELPER_NAME, helper.map_err(|error| error.to_string())));
            checks.push(Check::new("environment", environment(&self.mac.exposed)));
        } else {
            checks.push(Check::new(
                "bubblewrap",
                self.bubblewrap(found.bubblewrap.as_deref()).await,
            ));
            checks.push(Check::new("socat", self.version(found.socat.as_deref(), "-V").await));
        }
        if self.system == HostOs::Linux && found.package.is_some() {
            let missing = format!("{} is missing or not executable", found.seccomp.display());
            let helper = found.has_seccomp.then(|| "installed".to_owned());
            checks.push(Check::new("seccomp", helper.ok_or(missing)));
        }
        if found.is_root {
            let text = "kinhin runs as root here; run it as an ordinary user".to_owned();
            checks.push(Check::new("user", Err(text)));
        }
        let is_ok = checks.iter().all(|check| check.is_ok);
        let (Some(node), Some(ripgrep), Some(srt), true) = (found.node, found.ripgrep, found.srt, is_ok) else {
            return (checks, None);
        };
        // Each check that is good has found its program.
        let linux = found.bubblewrap.zip(found.socat);
        let linux = linux.filter(|_| self.system == HostOs::Linux);
        let linux = linux.map(|(bubblewrap, socat)| LinuxTools { bubblewrap, socat });
        let tools = Tools {
            node,
            ripgrep,
            srt,
            linux,
        };
        (checks, Some(tools))
    }

    /// The programs, or everything that is wrong with them.
    pub(crate) async fn tools(&self) -> Result<Tools, SandboxProblem> {
        let (checks, tools) = self.requirements().await;
        let problems = checks.iter().filter(|check| !check.is_ok);
        let problems: Vec<_> = problems
            .map(|check| format!("{}: {}", check.name, check.detail))
            .collect();
        let detail = problems.join("; ");
        tools.ok_or(SandboxProblem::Requirement { detail })
    }

    fn look(&self) -> Found {
        let srt = (self.locate)("srt");
        let package = srt.as_deref().and_then(|srt| self.package(srt));
        let manifest = package.as_ref().map(|package| package.join("package.json"));
        let manifest = manifest.and_then(|file| read_bounded(&*self.os, &file, MANIFEST).ok());
        let manifest: Option<Value> = manifest.and_then(|bytes| serde_json::from_slice(&bytes).ok());
        let version = manifest.and_then(|manifest| Some(manifest.get("version")?.as_str()?.to_owned()));
        let arch = match self.arch {
            HostArch::Arm64 => "arm64",
            HostArch::X86_64 => "x64",
        };
        // Without it `srt` only warns, and leaves Unix sockets and namespaces open.
        let helper = package.clone().unwrap_or_default();
        let helper = helper.join("vendor/seccomp").join(arch).join("apply-seccomp");
        Found {
            node: (self.locate)("node"),
            ripgrep: (self.locate)("rg"),
            bubblewrap: (self.locate)("bwrap"),
            socat: (self.locate)("socat"),
            has_seatbelt: (self.locate)("sandbox-exec").is_some(),
            has_seccomp: self.os.check_executable(&helper).is_ok(),
            seccomp: helper,
            is_root: self.os.effective_user() == 0,
            srt,
            package,
            version,
        }
    }

    /// The npm package that the link `srt` leads into. Its version is read there, so that no unknown argument of `srt`
    /// matters.
    fn package(&self, srt: &Path) -> Option<PathBuf> {
        let real = PathBuf::from(self.probe.resolve_links(&text(srt)));
        let has_manifest = |folder: &&Path| self.os.metadata(&folder.join("package.json")).is_ok();
        real.ancestors().skip(1).find(has_manifest).map(Path::to_path_buf)
    }

    /// What `program` answers to `arguments`, or why it does not.
    async fn answer(&self, program: Option<&Path>, arguments: &[&str]) -> Result<String, String> {
        let program = program.ok_or("not installed".to_owned())?;
        let mut command = Command::new(program, arguments.iter().copied());
        command.timeout = ANSWER;
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        let result = result.map_err(|error| error.to_string())?;
        if result.exit_code != 0 {
            return Err(format!("{} ended with {}", program.display(), result.exit_code));
        }
        Ok(result.stdout)
    }

    /// The version of `program`, the first word of its answer that is one.
    async fn version(&self, program: Option<&Path>, argument: &str) -> Result<String, String> {
        let answer = self.answer(program, &[argument]).await?;
        let mut words = answer.split_whitespace().map(|word| word.trim_start_matches('v'));
        let version = words.find(|word| word.starts_with(|first: char| first.is_ascii_digit()));
        version.map(str::to_owned).ok_or("unreadable version".to_owned())
    }

    async fn node(&self, program: Option<&Path>) -> Result<String, String> {
        let version = self.version(program, "--version").await?;
        let (Some(found), Some(minimum)) = (major_and_minor(&version), major_and_minor(MINIMUM_NODE)) else {
            return Err("unreadable version".to_owned());
        };
        if found < minimum {
            return Err(format!("{version} is older than {MINIMUM_NODE}"));
        }
        Ok(version)
    }

    /// Whether bubblewrap can make the namespaces that a run needs. Ubuntu refuses them since 23.10.
    async fn bubblewrap(&self, program: Option<&Path>) -> Result<String, String> {
        let version = self.version(program, "--version").await?;
        let namespaces = [
            "--ro-bind",
            "/",
            "/",
            "--unshare-user",
            "--unshare-pid",
            "--unshare-net",
            "--unshare-ipc",
            "true",
        ];
        let made = self.answer(program, &namespaces).await;
        let made = made.map_err(|_| {
            "this system does not let it make namespaces; on Ubuntu, add the AppArmor profile in docs/tasks.md (Sandboxed \
             runs on Linux)"
                .to_owned()
        });
        made.map(|_| version)
    }
}

fn srt_version(found: &Found) -> Result<String, String> {
    let srt = found.srt.as_ref().ok_or("not installed".to_owned())?;
    let version = found.version.clone();
    let version = version.ok_or(format!("cannot tell the version of {}", srt.display()))?;
    if version != SRT_VERSION {
        return Err(format!("{version} is installed, kinhin needs {SRT_VERSION}"));
    }
    Ok(version)
}

fn major_and_minor(version: &str) -> Option<(u32, u32)> {
    let (major, rest) = version.split_once('.')?;
    let (minor, _) = rest.split_once('.').unwrap_or((rest, ""));
    major.parse().ok().zip(minor.parse().ok())
}
