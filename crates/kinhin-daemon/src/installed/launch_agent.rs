//! The `LaunchAgent` on macOS. `Daemon+LaunchAgent.swift`.

use std::collections::BTreeMap;
use std::io::{Cursor, ErrorKind};
use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_core::Error;
use kinhin_core::command::CommandError;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::ShellResult;
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::{InstalledDaemon, MAX_FILE_BYTES, ServiceError, ServicePlace, escaped};

const LABEL: &str = "com.kinhin.daemon";
/// The path, because a bare name would be looked for in the working directory or in PATH.
const LAUNCHCTL: &str = "/bin/launchctl";
/// In seconds.
const TIME_LIMIT: u64 = 30;
/// As for a restart in Swift: launchd first waits for the old daemon to end.
const RESTART_TIME_LIMIT: u64 = 60;
/// How long launchd may take to turn the process it made into the daemon.
const START_LIMIT: Duration = Duration::from_secs(10);
const START_POLL: Duration = Duration::from_millis(100);
const TART_HOME: &str = "TART_HOME";

type Variables = BTreeMap<String, String>;

/// The `tart_home:` of the config, which the agent passes on as `TART_HOME`, so that it is set before the daemon reads the
/// config.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TartHome {
    /// The config says this. Without one the variable goes.
    Configured(Option<String>),
    /// The config could not be read, so the agent keeps the variable it has.
    Unknown,
}

pub(super) fn file(place: ServicePlace<'_>) -> PathBuf {
    let moved = place.launch_agents.filter(|folder| !folder.is_empty());
    moved
        .map_or_else(|| place.home.join("Library/LaunchAgents"), PathBuf::from)
        .join(format!("{LABEL}.plist"))
}

/// The text of the agent.
pub(super) fn plist(binary: &str, logs: &Path, variables: &Variables) -> String {
    let log = |name| escaped(&logs.join(name).to_string_lossy());
    let (binary, stdout, stderr) = (escaped(binary), log("daemon.out.log"), log("daemon.err.log"));
    let entries: Vec<String> = variables
        .iter()
        .map(|(name, value)| {
            let (name, value) = (escaped(name), escaped(value));
            format!("        <key>{name}</key>\n        <string>{value}</string>\n")
        })
        .collect();
    let variables = if entries.is_empty() {
        String::new()
    } else {
        let entries = entries.concat();
        format!("    <key>EnvironmentVariables</key>\n    <dict>\n{entries}    </dict>\n")
    };
    format!(
        r#"<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>{LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>{binary}</string>
        <string>daemon</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>{stdout}</string>
    <key>StandardErrorPath</key>
    <string>{stderr}</string>
{variables}</dict>
</plist>"#
    )
}

/// The program that an agent runs.
pub(super) fn program(plist: &[u8]) -> Option<String> {
    let root = plist::Value::from_reader(Cursor::new(plist)).ok()?;
    let arguments = root.as_dictionary()?.get("ProgramArguments")?.as_array()?;
    Some(arguments.first()?.as_string()?.to_owned())
}

/// The `EnvironmentVariables` of an agent, as far as they are text.
fn variables_in(plist: &[u8]) -> Result<Variables, plist::Error> {
    let root = plist::Value::from_reader(Cursor::new(plist))?;
    let variables = root
        .as_dictionary()
        .and_then(|root| root.get("EnvironmentVariables"))
        .and_then(plist::Value::as_dictionary);
    let variables = variables.into_iter().flatten();
    Ok(variables
        .filter_map(|(name, value)| Some((name.clone(), value.as_string()?.to_owned())))
        .collect())
}

/// The first line of `launchctl print` that starts with `prefix`, without its indentation. The job's own lines come first;
/// later ones belong to sections inside.
fn line<'a>(output: &'a str, prefix: &str) -> Option<&'a str> {
    output.lines().map(str::trim).find(|line| line.starts_with(prefix))
}

const STATE: &str = "state = ";
const LAST_EXIT_CODE: &str = "last exit code = ";

/// What an error may show of `launchctl print`. The rest lists the agent's environment, where a collector's
/// `OTEL_EXPORTER_OTLP_HEADERS` is kept.
fn summary(output: &str) -> String {
    let lines: Vec<_> = [STATE, LAST_EXIT_CODE]
        .iter()
        .filter_map(|prefix| line(output, prefix))
        .collect();
    lines.join(", ")
}

/// Whether the daemon ended without an error, or never.
fn never_failed(output: &str) -> bool {
    let last_exit = line(output, LAST_EXIT_CODE).map(|line| line.trim_start_matches(LAST_EXIT_CODE));
    // A code can come with its name, as in `78: EX_CONFIG`. One that cannot be read is no sign of health.
    last_exit.is_none_or(|code| code == "(never exited)" || code.split(':').next() == Some("0"))
}

/// Whether the daemon runs. That launchd took the agent is not enough: the daemon may have ended at once.
fn is_healthy(output: &str) -> bool {
    line(output, STATE) == Some("state = running") && never_failed(output)
}

/// Whether launchd is still at it: `bootstrap` returns before the process it makes, `xpcproxy`, has become the daemon.
fn is_starting(output: &str) -> bool {
    let state = line(output, STATE);
    matches!(state, Some("state = spawn scheduled" | "state = xpcproxy")) && never_failed(output)
}

impl InstalledDaemon {
    /// The agent for `binary`.
    pub(super) fn agent(&self, binary: &str, tart_home: TartHome) -> String {
        let mut variables = self.variables();
        if let TartHome::Configured(tart_home) = tart_home {
            let old = variables.remove(TART_HOME);
            match (tart_home, old) {
                (Some(new), _) => drop(variables.insert(TART_HOME.to_owned(), new)),
                (None, Some(old)) => {
                    let text = format!("removing {TART_HOME}={old} from the LaunchAgent: the config no longer sets it");
                    self.log().info("daemon", &text);
                }
                (None, None) => {}
            }
        }
        plist(binary, &self.host.paths.logs(), &variables)
    }

    /// The variables of the agent that is installed. An install keeps them, as the user may have added some.
    fn variables(&self) -> Variables {
        let why = match read_bounded(&*self.host.os, &self.file, MAX_FILE_BYTES) {
            Ok(plist) => match variables_in(&plist) {
                Ok(variables) => return variables,
                Err(error) => error.to_string(),
            },
            Err(Error::Os(error)) if error.kind() == ErrorKind::NotFound => return Variables::new(),
            Err(error) => error.to_string(),
        };
        let text = format!("could not read {} to keep its environment: {why}", self.file.display());
        self.log().warn("daemon", &text);
        Variables::new()
    }

    /// Hands the agent to launchd, which starts the daemon. An agent that it has already goes first: launchd would keep the
    /// old daemon otherwise.
    pub(super) async fn load_agent(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let (domain, file) = (self.domain(), self.file.to_string_lossy());
        let job = format!("{domain}/{LABEL}");
        let bootout = self.launchctl(&["bootout", &domain, &file], cancel).await?;
        // That is fine when there was none.
        if !bootout.succeeded() && self.launchctl(&["print", &job], cancel).await?.succeeded() {
            return Err(ServiceError::BootoutFailed(reason(&bootout)));
        }
        let bootstrap = self.launchctl(&["bootstrap", &domain, &file], cancel).await?;
        if !bootstrap.succeeded() {
            return Err(ServiceError::BootstrapFailed(bootstrap.stderr));
        }
        let limit = Instant::now() + START_LIMIT;
        let status = loop {
            let status = self.launchctl(&["print", &job], cancel).await?;
            if !is_starting(&status.stdout) || Instant::now() >= limit {
                break status;
            }
            sleep(START_POLL).await;
        };
        if status.succeeded() && is_healthy(&status.stdout) {
            return Ok(());
        }
        let said = [status.stderr.trim(), &summary(&status.stdout)]
            .into_iter()
            .find(|text| !text.is_empty())
            .unwrap_or("launchctl did not report a running daemon")
            .to_owned();
        Err(ServiceError::StartFailed(said))
    }

    /// Lets launchd have the agent of the file in the place of the one it has, as far as it does.
    pub(super) async fn reload_agent(&self, cancel: &CancellationToken) {
        let (domain, file) = (self.domain(), self.file.to_string_lossy());
        for step in ["bootout", "bootstrap"] {
            let done = self.launchctl(&[step, &domain, &file], cancel).await;
            self.note_failure(&format!("launchctl {step}"), done);
        }
    }

    pub(super) async fn uninstall_agent(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let file = self.file.to_string_lossy();
        let stopped = self.launchctl(&["bootout", &self.domain(), &file], cancel).await;
        self.note_failure("launchctl bootout", stopped);
        // The older way, for a macOS that does not take the first. Both do nothing without an agent.
        let unloaded = self.launchctl(&["unload", &file], cancel).await;
        if let Err(error) = unloaded.map_err(|error| error.to_string())
            && !error.contains("No such file")
        {
            let text = format!("could not run launchctl unload ({error}); removing the plist anyway");
            self.log().warn("daemon", &text);
        }
        self.remove_file()
    }

    pub(super) async fn restart_agent(&self, cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        let job = format!("{}/{LABEL}", self.domain());
        self.run(
            Path::new(LAUNCHCTL),
            &["kickstart", "-k", &job],
            RESTART_TIME_LIMIT,
            cancel,
        )
        .await
    }

    /// Where launchd keeps the agents of this user while they are logged in.
    fn domain(&self) -> String {
        format!("gui/{}", self.host.os.effective_user())
    }

    async fn launchctl(&self, arguments: &[&str], cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        self.run(Path::new(LAUNCHCTL), arguments, TIME_LIMIT, cancel).await
    }
}

/// Why a command failed, in its own words.
pub(super) fn reason(result: &ShellResult) -> String {
    match result.stderr.trim() {
        "" => format!("exit {}", result.exit_code),
        words => words.to_owned(),
    }
}
