//! The MSI, which Windows Installer installs for the whole machine. Windows asks the user for permission.

use std::fs::{File, OpenOptions};
use std::io;
use std::path::{Path, PathBuf};
use std::time::Duration;

use tokio_util::sync::CancellationToken;

use super::{UpdateError, Updater};
use crate::command::Command;

/// With the time that the question of Windows waits for an answer.
const TIME_LIMIT: Duration = Duration::from_mins(30);

/// Opens a package to read it. On Windows nobody can change, replace or remove it until the file is closed.
pub(super) fn open_alone(path: &Path) -> io::Result<File> {
    let mut options = OpenOptions::new();
    #[cfg(windows)]
    {
        use std::os::windows::fs::OpenOptionsExt;
        /// `FILE_SHARE_READ`: others may only read it, too.
        const SHARE_READ: u32 = 1;
        options.share_mode(SHARE_READ);
    }
    options.read(true).open(path)
}

impl Updater {
    /// Installs `package`. It is not cut short: Windows Installer would go on without us.
    pub(super) async fn run_installer(&self, package: &Path) -> Result<(), UpdateError> {
        let windows = self.system_root.clone().unwrap_or("C:\\Windows".into());
        // The full path, so that no other program with this name runs.
        let program = PathBuf::from(windows).join("System32").join("msiexec.exe");
        let package = package.to_string_lossy();
        let command = Command {
            timeout: TIME_LIMIT,
            // It shows its progress and asks nothing itself.
            ..Command::new(program, ["/i", &*package, "/passive", "/norestart"])
        };
        let result = self.runner.run(&command, &CancellationToken::new()).await?;
        let why = match result.exit_code {
            // The last two: done, and a file that is in use goes when Windows starts again.
            0 | 1641 | 3010 => return Ok(()),
            1602 => "the installation was cancelled; nothing was changed".to_owned(),
            1618 => "Windows is installing something else; try again when that is done".to_owned(),
            code => format!("Windows Installer failed (exit {code}); the old version is still there"),
        };
        Err(UpdateError::Installer(why))
    }
}
