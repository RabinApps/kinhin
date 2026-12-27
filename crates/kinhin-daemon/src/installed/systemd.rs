//! The user unit on Linux. `Daemon+Systemd.swift`.

use std::path::{Path, PathBuf};

use kinhin_core::command::{CommandError, failure_excerpt};
use kinhin_core::executable;
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

use super::{InstalledDaemon, ServiceError, ServicePlace};

const UNIT: &str = "kinhin.service";
/// In seconds. Longer than the daemon takes to let go of its instances.
const TIME_LIMIT: u64 = 60;

/// `$XDG_CONFIG_HOME/systemd/user`, or `~/.config/systemd/user`.
pub(super) fn file(place: ServicePlace<'_>) -> PathBuf {
    let configured = place.xdg_config_home.map(Path::new);
    let config = configured
        .filter(|folder| folder.has_root())
        .map_or_else(|| place.home.join(".config"), Path::to_path_buf);
    config.join("systemd/user").join(UNIT)
}

/// The text of the unit.
pub(super) fn unit(binary: &str) -> Result<String, ServiceError> {
    require_usable(binary)?;
    // `%` starts a specifier. A `$` stays single: systemd expands variables in the arguments only, and would look for a
    // program with `$$` in its name.
    let binary = binary.replace('%', "%%");
    // Not in Swift. By default systemd ends every process the daemon started with it, also the jobs that run on the
    // machine itself, which are to go on while the daemon restarts.
    Ok(format!(
        r#"[Unit]
Description=kinhin CI runner fleet
Wants=network-online.target
After=network-online.target

[Service]
ExecStart="{binary}" daemon
Restart=always
RestartSec=5
KillMode=process

[Install]
WantedBy=default.target
"#
    ))
}

/// The program that a unit runs, as [`unit`] writes it. A line that someone else wrote in another way names none.
pub(super) fn program(unit: &[u8]) -> Option<String> {
    let mut lines = str::from_utf8(unit).ok()?.lines();
    let command = lines.find_map(|line| line.strip_prefix("ExecStart=\""))?;
    Some(command.split_once('"')?.0.replace("%%", "%"))
}

/// Refuses a path that `ExecStart=` cannot name. A line break would end the line and make the rest of the path settings
/// of the unit; systemd itself refuses a path with any other control character, a quote or a backslash.
fn require_usable(binary: &str) -> Result<(), ServiceError> {
    if binary.contains(|character: char| character.is_control() || matches!(character, '"' | '\'' | '\\')) {
        return Err(ServiceError::UnusablePath(binary.to_owned()));
    }
    Ok(())
}

impl InstalledDaemon {
    pub(super) async fn load_unit(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        for arguments in [&["daemon-reload"][..], &["enable", UNIT], &["restart", UNIT]] {
            let result = self.systemctl(arguments, cancel).await?;
            if !result.succeeded() {
                let why = failure_excerpt(&result, &self.host.redactor);
                let arguments = arguments.join(" ");
                return Err(ServiceError::UnitFailed(format!("systemctl --user {arguments}: {why}")));
            }
        }
        Ok(())
    }

    /// Lets systemd read the unit again and run it, as far as it does. A daemon that still runs is left alone.
    pub(super) async fn reload_unit(&self, cancel: &CancellationToken) {
        for arguments in [&["daemon-reload"][..], &["start", UNIT]] {
            let done = self.systemctl(arguments, cancel).await;
            self.note_failure(&format!("systemctl {}", arguments.join(" ")), done);
        }
    }

    pub(super) async fn uninstall_unit(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let stopped = self.systemctl(&["disable", "--now", UNIT], cancel).await;
        self.note_failure("systemctl disable", stopped);
        self.remove_file()?;
        let reloaded = self.systemctl(&["daemon-reload"], cancel).await;
        self.note_failure("systemctl daemon-reload", reloaded);
        Ok(())
    }

    pub(super) async fn restart_unit(&self, cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        self.systemctl(&["restart", UNIT], cancel).await
    }

    async fn systemctl(&self, arguments: &[&str], cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        let host = &self.host;
        // The folders of the system come before PATH, so that a `systemctl` planted there is not the one that runs.
        let program = executable::find(&*host.os, "systemctl", None, host.path.as_deref(), &[]);
        let program = program.unwrap_or(PathBuf::from("/usr/bin/systemctl"));
        let arguments: Vec<_> = ["--user"].iter().chain(arguments).copied().collect();
        self.run(&program, &arguments, TIME_LIMIT, cancel).await
    }
}
