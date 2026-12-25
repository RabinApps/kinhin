//! Whether Tart works. `TartHealth.swift`.

use std::time::Duration;

use kinhin_core::command::{Command, TIMED_OUT};
use kinhin_domain::{HostOs, RuntimeError, RuntimeHealth, ShellResult};
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use crate::Error;
use crate::tool::Tool;

/// Installs Tart. The whole tap is trusted, not only Tart: it needs Softnet from there, and Homebrew installs nothing
/// otherwise and says that all went well.
pub const TART_INSTALL_COMMAND: &str =
    "brew tap openai/tools && brew trust openai/tools && brew install openai/tools/tart";

const VERSION_TIMEOUT: Duration = Duration::from_secs(10);
const LOG_TIMEOUT: Duration = Duration::from_secs(15);
/// What macOS logs when it does not let a program run because of its signature.
///
/// `log` writes its own arguments to the log, so a search for these words always finds itself: its entries are left out.
/// `tart` has to be a whole word, as "start" contains it.
const KILLS: &str = concat!(
    r"process != 'log' AND eventMessage MATCHES[c] '(?s).*\\btart\\b.*' AND ",
    "(eventMessage CONTAINS[c] 'AMFI' OR eventMessage CONTAINS[c] 'Code Signature Invalid' ",
    "OR eventMessage CONTAINS[c] 'notari')",
);
/// Some versions of `log` first repeat the search, which has the very words looked for.
const REPEATED: &str = "Filtering the log data";
/// What every surface says about a Tart that did not answer.
const NO_ANSWER: &str =
    "`tart --version` did not answer in time. The Mac may be busy: check again before you reinstall anything";
/// SIGKILL, as a shell tells it and as it is.
const KILLED: [i32; 2] = [137, 9];

impl TartRuntime {
    pub(super) async fn check_health(&self) -> RuntimeHealth {
        if self.host.os != HostOs::MacOs {
            return RuntimeHealth::Broken(Error::TartNeedsMac.to_string());
        }
        let Ok(tool) = self.tool() else {
            return missing("tart", TART_INSTALL_COMMAND);
        };
        let version = tool.command(["--version"], VERSION_TIMEOUT);
        let result = tool.run(&version, &CancellationToken::new()).await;
        if result.as_ref().is_ok_and(is_version) {
            return self.check_softnet();
        }
        if self.was_killed(&result).await {
            return missing("tart (notarization rollback)", "reinstall from the OpenAI tap");
        }
        let why = match result {
            Err(error) => error.to_string(),
            Ok(result) if result.exit_code == TIMED_OUT => return RuntimeHealth::TimedOut(NO_ANSWER.to_owned()),
            Ok(result) => format!("exited with code {}: {}", result.exit_code, tool.excerpt(&result)),
        };
        RuntimeHealth::Broken(why)
    }

    /// Without Softnet no VM starts when every one has to be behind it.
    fn check_softnet(&self) -> RuntimeHealth {
        if self.settings.softnet && self.softnet().is_none() {
            return RuntimeHealth::Broken(Error::SoftnetMissing("tart_softnet: true").to_string());
        }
        RuntimeHealth::Ready
    }

    /// Whether macOS ended Tart because of its signature, as it did with builds from the tap (openai/homebrew-tools#27).
    async fn was_killed(&self, result: &Result<ShellResult, RuntimeError>) -> bool {
        if result.as_ref().is_ok_and(|result| KILLED.contains(&result.exit_code)) {
            return true;
        }
        let log = Tool::new("/usr/bin/log".into(), self.services.clone());
        let show = ["show", "--last", "5m", "--style", "compact", "--predicate", KILLS];
        let show = Command {
            timeout: LOG_TIMEOUT,
            ..Command::new(log.program(), show)
        };
        match log.run(&show, &CancellationToken::new()).await {
            Ok(said) => {
                let entries = said.stdout.lines().filter(|line| !line.starts_with(REPEATED));
                entries
                    .map(str::to_lowercase)
                    .any(|entry| entry.contains("amfi") || entry.contains("code signature invalid"))
            }
            Err(error) => {
                let text = format!("could not read the unified log for AMFI evidence: {error}");
                self.services.log.warn("tart", &text);
                false
            }
        }
    }
}

fn missing(tool: &str, fix: &str) -> RuntimeHealth {
    RuntimeHealth::Missing {
        tool: tool.to_owned(),
        fix: fix.to_owned(),
    }
}

/// Whether Tart answered with its version. Before 2.40 there was text around the number.
fn is_version(result: &ShellResult) -> bool {
    let said = result.stdout.trim();
    let (number, extra) = said.find(['-', '+']).map_or((said, None), |at| {
        (said.get(..at).unwrap_or_default(), said.get(at + 1..))
    });
    let is_number = |part: &str| !part.is_empty() && part.bytes().all(|byte| byte.is_ascii_digit());
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'-');
    let is_bare = (2..=3).contains(&number.split('.').count())
        && number.split('.').all(is_number)
        && extra.is_none_or(|extra| !extra.is_empty() && extra.bytes().all(is_plain));
    result.succeeded() && (said.contains("tart version") || is_bare)
}

#[cfg(test)]
mod tests {
    use super::*;

    // TartHealthTests
    #[test]
    fn a_version_is_told_from_anything_else() {
        for (said, expected) in [
            ("tart version 2.32.1\n", true),
            ("2.40.0\n", true),
            ("2.40", true),
            ("2.40.0-beta.1", true),
            ("2.40.0+a", true),
            ("2", false),
            ("2.40.0.1", false),
            ("2..1", false),
            ("2.40.0-", false),
            ("2.40.0-a b", false),
            ("", false),
            ("usage: tart", false),
        ] {
            let result = |exit_code| ShellResult {
                exit_code,
                stdout: said.to_owned(),
                stderr: String::new(),
            };
            assert_eq!(is_version(&result(0)), expected, "{said}");
            assert!(!is_version(&result(1)), "{said}");
        }
    }
}
