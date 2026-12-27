//! Opens a page in the browser of the user.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::paths::Platform;
use tokio_util::sync::CancellationToken;

use crate::process::Machine;

/// `xdg-open` ends with the browser when it had to start one, and stopping it would close that.
const BROWSER_TIME: Duration = Duration::from_hours(24);
/// Starts it in a session of its own, where it stays when we end, and holds no pipe of ours.
const DETACHED: &str = "exec setsid -f xdg-open \"$1\" </dev/null >/dev/null 2>&1";

/// What opens a page on this system.
pub(super) struct Browser {
    platform: Platform,
    runner: Arc<dyn CommandRunner>,
    /// On Linux there is nothing without a desktop: `xdg-open` would start a browser for the terminal, which nobody sees.
    has_desktop: bool,
    windows: PathBuf,
}

impl Browser {
    pub(super) fn new(machine: &Machine) -> Self {
        Self {
            platform: machine.platform,
            runner: Arc::clone(&machine.runner),
            has_desktop: ["WAYLAND_DISPLAY", "DISPLAY"]
                .iter()
                .any(|name| machine.variable(name).is_some()),
            windows: machine.variable("SystemRoot").unwrap_or("C:\\Windows".into()).into(),
        }
    }

    /// Opens `page` and says whether that worked. On Linux this can take as long as the browser is open.
    pub(super) async fn open(&self, page: &str) -> bool {
        self.run(("xdg-open".into(), vec![page]), page).await
    }

    /// Opens `page` if that is possible, and does not wait for the browser.
    pub(super) async fn open_beside(&self, page: &str) {
        self.run(("sh".into(), vec!["-c", DETACHED, "sh", page]), page).await;
    }

    /// Runs the command that opens `page`, which is `on_linux` there.
    async fn run(&self, on_linux: (PathBuf, Vec<&str>), page: &str) -> bool {
        let (program, arguments) = match self.platform {
            Platform::MacOs => ("/usr/bin/open".into(), vec![page]),
            Platform::Linux if !self.has_desktop => return false,
            Platform::Linux => on_linux,
            Platform::Windows => {
                let program = self.windows.join("System32").join("rundll32.exe");
                (program, vec!["url.dll,FileProtocolHandler", page])
            }
        };
        let command = Command {
            timeout: BROWSER_TIME,
            ..Command::new(program, arguments)
        };
        let opened = self.runner.run(&command, &CancellationToken::new()).await;
        opened.is_ok_and(|result| result.succeeded())
    }
}
