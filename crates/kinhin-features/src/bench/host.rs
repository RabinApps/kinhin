//! Scripts on this machine itself, each in a folder of the run. The runner of host mode is not needed: no job runs.

use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_core::os::Os;
use kinhin_core::private_file::create_private_directory;
use kinhin_domain::{HostOs, HostSandboxMode, InstanceId, Secret, ShellResult};
use tokio_util::sync::CancellationToken;

use super::{Bench, BenchError, on_disk, scripts};

/// Gives a command only the variables that it is given, and not those of kinhin, which can hold credentials.
const ENV: &str = "/usr/bin/env";

/// This machine.
#[derive(Clone)]
pub(super) struct HostPlace {
    commands: Arc<dyn CommandRunner>,
    os: Arc<dyn Os>,
    /// Where the folders are.
    folder: PathBuf,
    home: PathBuf,
    path: OsString,
}

impl HostPlace {
    /// This machine, or why no script runs on it.
    pub(super) fn new(bench: &Bench, scratch: &Path) -> Result<Self, String> {
        if bench.facts.os == HostOs::Windows {
            return Err("the scripts of a benchmark need a Mac or Linux".to_owned());
        }
        if let HostSandboxMode::Refuse(scope) = &bench.host_sandbox {
            let text = "and jobs on this machine itself have none";
            return Err(format!("{scope} asks for isolation, {text}"));
        }
        Ok(Self {
            commands: Arc::clone(&bench.video.commands),
            os: Arc::clone(&bench.os),
            folder: scratch.join("host"),
            home: bench.home.clone(),
            path: bench.path.clone().unwrap_or_default(),
        })
    }

    fn at(&self, id: &InstanceId) -> PathBuf {
        self.folder.join(id.as_str())
    }

    pub(super) fn start(&self, id: &InstanceId) -> Result<(), BenchError> {
        let made = create_private_directory(&*self.os, &self.at(id));
        made.map_err(|error| BenchError::Disk {
            what: "a folder for its scripts",
            why: error.to_string(),
        })
    }

    pub(super) async fn exec(
        &self,
        id: &InstanceId,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, BenchError> {
        let folder = self.at(id);
        let shown = folder.to_string_lossy().into_owned();
        let words = [
            "-i".to_owned(),
            format!("HOME={}", self.home.to_string_lossy()),
            format!("PATH={}", self.path.to_string_lossy()),
            format!("TMPDIR={shown}"),
            format!("{}={shown}", scripts::FOLDER),
            "bash".to_owned(),
            "-ls".to_owned(),
        ];
        let command = Command {
            input: Some(Secret::new(script.as_bytes().to_vec())),
            directory: Some(folder),
            timeout,
            ..Command::new(ENV, words)
        };
        self.commands.run(&command, cancel).await.map_err(|error| match error {
            CommandError::Cancelled => BenchError::Cancelled,
            error => BenchError::Runtime(error.to_string()),
        })
    }

    pub(super) async fn remove(&self, id: &InstanceId) -> Result<(), BenchError> {
        let (os, folder) = (Arc::clone(&self.os), self.at(id));
        // There is no answer only when the process ends.
        on_disk(move || remove_folder(&*os, &folder)).await.unwrap_or(Ok(()))
    }
}

/// Removes `folder` with all that is in it. One that is not there is fine.
pub(super) fn remove_folder(os: &dyn Os, folder: &Path) -> Result<(), BenchError> {
    match os.remove_dir_all(folder) {
        Err(error) if error.kind() != std::io::ErrorKind::NotFound => {
            Err(BenchError::Runtime(format!("{}: {error}", folder.display())))
        }
        _ => Ok(()),
    }
}
