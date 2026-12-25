//! `issue`. `IssueCommand.swift`.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_core::paths::Platform;
use serde_json::json;
use tokio_util::sync::CancellationToken;

use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

/// Where GitHub asks what the report is about. `SupportLinks.reportAnIssue`.
const PAGE: &str = "https://github.com/RabinApps/kinhin/issues/new/choose";
/// `xdg-open` ends with the browser when it had to start one, and stopping it would close that.
const BROWSER_TIME: Duration = Duration::from_hours(24);

/// Opens the page, or only says where it is.
pub(super) async fn run(machine: Machine, print: bool, json: bool, output: &mut Output) -> Result<u8, Failure> {
    if json {
        output.print_json(&json!({"url": PAGE}));
    } else if print {
        output.print(PAGE);
    } else if open(&machine).await {
        output.print(&format!("Opened {PAGE}"));
    } else {
        output.print(&format!("Could not open a browser. Submit an issue at:\n{PAGE}"));
    }
    Ok(0)
}

async fn open(machine: &Machine) -> bool {
    let Some((program, arguments)) = opener(machine) else {
        return false;
    };
    let command = Command {
        timeout: BROWSER_TIME,
        ..Command::new(program, arguments)
    };
    let opened = machine.runner.run(&command, &CancellationToken::new()).await;
    opened.is_ok_and(|result| result.succeeded())
}

/// What opens a page on this system. On Linux there is nothing without a desktop: `xdg-open` would start a browser for the
/// terminal, which nobody sees.
fn opener(machine: &Machine) -> Option<(PathBuf, Vec<&'static str>)> {
    match machine.platform {
        Platform::MacOs => Some(("/usr/bin/open".into(), vec![PAGE])),
        Platform::Linux => {
            let has_desktop = ["WAYLAND_DISPLAY", "DISPLAY"]
                .iter()
                .any(|name| machine.variable(name).is_some());
            has_desktop.then(|| ("xdg-open".into(), vec![PAGE]))
        }
        Platform::Windows => {
            let windows = machine.variable("SystemRoot").unwrap_or("C:\\Windows".into());
            let program = PathBuf::from(windows).join("System32").join("rundll32.exe");
            Some((program, vec!["url.dll,FileProtocolHandler", PAGE]))
        }
    }
}
