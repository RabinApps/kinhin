//! Apple's Command Line Tools, which Homebrew needs to build from source. `DevTools.swift`.

use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner};
use kinhin_domain::{HostFacts, HostOs, OsVersion};
use kinhin_schema::rpc::DoctorReplyCheck;
use tokio_util::sync::CancellationToken;

use super::check;

/// Both commands answer at once.
const TIME_LIMIT: Duration = Duration::from_secs(15);

/// The Command Line Tools of a Mac.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CommandLineTools {
    /// They have this version, on this macOS.
    Installed {
        /// Theirs, without the number of the build.
        version: String,
        /// That of the Mac.
        system: OsVersion,
    },
    /// They were never installed, or nobody could tell.
    Missing,
    /// They are there, but nothing says that they are the ones to use.
    Unselected,
}

impl CommandLineTools {
    /// Those of the machine that `facts` describes. `None` when that is no Mac.
    pub(crate) async fn find(facts: &HostFacts, runner: &dyn CommandRunner) -> Option<Self> {
        if facts.os != HostOs::MacOs {
            return None;
        }
        // Homebrew goes by the same receipt.
        let receipt = ask(
            runner,
            "/usr/sbin/pkgutil",
            "--pkg-info=com.apple.pkg.CLTools_Executables",
        )
        .await;
        let version = receipt.as_deref().and_then(version);
        Some(match version {
            None => Self::Missing,
            Some(_) if ask(runner, "/usr/bin/xcode-select", "-p").await.is_none() => Self::Unselected,
            Some(version) => Self::Installed {
                version,
                system: facts.os_version,
            },
        })
    }

    fn is_up_to_date(&self) -> bool {
        match self {
            Self::Installed { version, system } => {
                // Apple has them for each release of macOS, not for each patch.
                let mut parts = version.split('.').map(|part| part.parse().unwrap_or(0));
                let release: (u32, u32) = (parts.next().unwrap_or(0), parts.next().unwrap_or(0));
                release >= (system.major, system.minor)
            }
            Self::Missing | Self::Unselected => false,
        }
    }
}

/// What `program` says, or `None` when it fails or says nothing.
async fn ask(runner: &dyn CommandRunner, program: &str, argument: &str) -> Option<String> {
    let command = Command {
        timeout: TIME_LIMIT,
        ..Command::new(program, [argument])
    };
    let result = runner.run(&command, &CancellationToken::new()).await.ok()?;
    let text = result.stdout.trim();
    (result.succeeded() && !text.is_empty()).then(|| text.to_owned())
}

/// `26.6.0` in the line `version: 26.6.0.0.1781586589`.
fn version(receipt: &str) -> Option<String> {
    let values = receipt.lines().filter_map(|line| line.trim().strip_prefix("version:"));
    let version = values.map(str::trim).find(|version| !version.is_empty())?;
    Some(version.split('.').take(3).collect::<Vec<_>>().join("."))
}

/// The row. Unlike in Swift it is only bad with `are_needed`: nothing but Homebrew uses them, to install Tart.
pub(super) fn row(found: &CommandLineTools, are_needed: bool) -> DoctorReplyCheck {
    let is_fine = found.is_up_to_date();
    let detail = match found {
        CommandLineTools::Installed { version, .. } if is_fine => format!("version {version} — up to date"),
        CommandLineTools::Installed { version, system } => {
            format!("version {version} is older than macOS {system} — Homebrew will refuse to build")
        }
        CommandLineTools::Missing => "not installed — Homebrew needs it to build from source".to_owned(),
        CommandLineTools::Unselected => "xcode-select points nowhere — reinstall and re-select".to_owned(),
    };
    let action = (!is_fine).then_some("fix_clt");
    check("clt", "Command Line Tools", is_fine || !are_needed, detail, action)
}
