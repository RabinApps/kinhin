//! Ends what a sandboxed run left behind. `SandboxReaper.swift`.
//!
//! On Linux the kernel ends every process of a run with its process namespace, whatever they do. So only what is around the
//! sandbox can be left, when `srt` or kinhin was killed: bubblewrap, `srt` itself and the `socat` of its proxy.
//!
//! On a Mac a process can leave its group, but not its sandbox. So the helper asks the system about each process of the user:
//! one that may read a file of this run and may not read a file that is closed to all runs is of this run.

use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::HostOs;
use tokio::task::spawn_blocking;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::{RunFolder, Sandbox};

/// What goes to the log.
const COMPONENT: &str = "sandbox";
/// How often it looks again. What was killed needs a moment to be gone.
const LOOKS: usize = 50;
/// How long it waits in between.
const PAUSE: Duration = Duration::from_millis(100);
/// The arguments of a process are no longer.
const ARGUMENTS: u64 = 4 * 1024 * 1024;

impl Sandbox {
    /// Ends the processes of the run in `folder`, and returns once they are gone. An error says that some may go on.
    pub(crate) async fn reap(&self, folder: &RunFolder) -> Result<(), String> {
        if self.system == HostOs::MacOs {
            self.reap_mac(folder).await
        } else {
            self.reap_linux(folder).await;
            Ok(())
        }
    }

    async fn reap_mac(&self, folder: &RunFolder) -> Result<(), String> {
        let (os, inside) = (Arc::clone(&self.os), PathBuf::from(folder.inside_marker()));
        // Without it nothing has run in this folder yet.
        let marked = inside.clone();
        let looking = spawn_blocking(move || os.symlink_metadata(&marked).map_err(|error| error.kind()));
        if looking.await.unwrap_or(Err(ErrorKind::Other)) == Err(ErrorKind::NotFound) {
            return Ok(());
        }
        let real = |path: &str| PathBuf::from(self.probe.resolve_links(path));
        // The system compares paths without links.
        let (inside, outside) = (real(&folder.inside_marker()), real(&folder.outside_marker()));
        let ended = self.mac.helper.end_run(&inside, &outside).await;
        let ended = ended.map_err(|error| format!("what a run left behind may go on: {error}"))?;
        self.tell(ended);
        Ok(())
    }

    fn tell(&self, ended: usize) {
        if ended > 0 {
            let text = format!("ended {ended} process(es) that a task left behind");
            self.log.info(COMPONENT, &text);
        }
    }

    async fn reap_linux(&self, folder: &RunFolder) {
        let mut ended = 0;
        for _ in 0..LOOKS {
            let (sandbox, place) = (self.clone(), folder.clone());
            // It fails only when the process ends.
            let left = spawn_blocking(move || sandbox.left_of(&place))
                .await
                .unwrap_or_default();
            if left.is_empty() {
                self.tell(ended);
                return;
            }
            ended = ended.max(left.len());
            let script = ["-c", r#"kill -KILL "$@""#, "sh"].map(str::to_owned);
            let kill = Command::new("/bin/sh", script.into_iter().chain(left));
            // One that has just ended by itself is an error too. The next look tells.
            drop(self.commands.run(&kill, &CancellationToken::new()).await);
            sleep(PAUSE).await;
        }
        let text = format!("processes around {} go on although they were killed", folder.root());
        self.log.warn(COMPONENT, &text);
    }

    /// The ids of the processes of this user that belong to the run in `folder`. A process in a sandbox can call itself what
    /// it wants. It can only harm itself with that: it has no way to hide the ones around it.
    fn left_of(&self, folder: &RunFolder) -> Vec<String> {
        let names = self.os.read_dir(&self.processes).unwrap_or_default();
        let ids = names.iter().filter_map(|name| name.to_str());
        let ids = ids.filter(|name| name.parse::<u32>().is_ok());
        let user = self.os.effective_user();
        let is_left = |id: &&str| {
            let process = self.processes.join(id);
            let is_ours = self.os.metadata(&process).is_ok_and(|info| info.owner == user);
            // One that has ended meanwhile has none.
            is_ours && is_around(&self.arguments_of(&process), folder)
        };
        ids.filter(is_left).map(str::to_owned).collect()
    }

    fn arguments_of(&self, process: &Path) -> Vec<String> {
        let bytes = read_bounded(&*self.os, &process.join("cmdline"), ARGUMENTS).unwrap_or_default();
        let arguments = bytes.split(|byte| *byte == 0);
        arguments
            .map(|argument| String::from_utf8_lossy(argument).into_owned())
            .collect()
    }
}

fn is_around(arguments: &[String], folder: &RunFolder) -> bool {
    let has = |argument: &str| arguments.iter().any(|other| other == argument);
    let is_bubblewrap = arguments.first().is_some_and(|program| program.ends_with("/bwrap"));
    let socket = format!("UNIX-LISTEN:{}/", folder.sockets());
    is_bubblewrap && has(&folder.work())
        || has("--settings") && has(&folder.settings())
        || arguments.iter().any(|argument| argument.starts_with(&socket))
}
