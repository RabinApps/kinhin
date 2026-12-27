//! bubblewrap and Landlock around the runner: how they are started, and how what is in there is found again.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use rustix::process::{getegid, geteuid};

use super::machine::SystemFiles;
use super::processes::{end_sandbox, note_sandbox, sandbox_of};
use crate::Error;
use crate::bubblewrap::{Sandbox, Tools, etc_files};
use crate::layout::Layout;
use crate::process_table::ProcessIdentity;
use crate::program::java_arguments;
use crate::shims::RELAY;
use crate::unix::cage::{Cage, Contents, Launch, Reaper};
use crate::unix::machine::remove_folder;
use crate::unix::sockets::Listener;

/// The port of the relay in the runner's own network, where nothing else listens.
const RELAY_PORT: u16 = 3128;

/// Holds the runners in with the programs of this machine.
pub struct LinuxCage {
    /// bubblewrap, with every link followed.
    pub bubblewrap: String,
    /// `socat`, with every link followed.
    pub socat: String,
    /// The files.
    pub os: Arc<dyn Os>,
    /// How long bubblewrap may take to make the first process of its sandbox.
    pub patience: Duration,
}

#[async_trait]
impl Cage for LinuxCage {
    /// The sandbox's own `/etc`.
    fn prepare(&self, layout: &Layout) -> Result<(), Error> {
        let (os, etc) = (self.os.as_ref(), layout.sandbox_etc());
        // A start after a stop finds that of the last runner.
        remove_folder(Path::new(&etc))?;
        create_private_directory(os, Path::new(&etc))?;
        let home = format!("{}/home", layout.link());
        let mut files = etc_files(geteuid().as_raw(), getegid().as_raw(), &home).into_iter();
        let made = files.try_for_each(|(name, text)| {
            let path = format!("{etc}/{name}");
            write_private_file(os, text.as_bytes(), Path::new(&path))
        });
        made.map_err(Error::from)
    }

    fn listen(&self, layout: &Layout) -> io::Result<(Listener, u16)> {
        Listener::own(&layout.relay_socket()).map(|listener| (listener, RELAY_PORT))
    }

    fn launch(&self, contents: Contents<'_>) -> Result<Launch, Error> {
        let Contents {
            layout,
            program,
            credential,
            relay_port,
        } = contents;
        let tools = Tools {
            bubblewrap: self.bubblewrap.clone(),
            socat: self.socat.clone(),
            cli: format!("{}/{RELAY}", layout.shims()),
        };
        let sandbox = Sandbox {
            layout,
            program,
            runner_folder: credential.folder(),
            tools: &tools,
            files: &SystemFiles,
        };
        let java = java_arguments(layout, program, credential, relay_port);
        let arguments = sandbox.runner_arguments(java, relay_port)?;
        Ok(Launch {
            program: self.bubblewrap.clone(),
            arguments,
            // It sets those of the runner itself.
            environment: Vec::new(),
            leads_group: false,
        })
    }

    async fn hold(
        &self,
        layout: &Layout,
        launcher: &ProcessIdentity,
        log: &str,
    ) -> Result<Option<ProcessIdentity>, Error> {
        let sandbox = sandbox_of(launcher, self.patience).await;
        let sandbox = sandbox.ok_or_else(|| no_sandbox(layout, log))?;
        // Else bubblewrap ends with its helper, and the sandbox with that. But nobody could tell.
        note_sandbox(self.os.as_ref(), layout, &sandbox).map(|()| Some(sandbox))
    }
}

/// Why bubblewrap made no sandbox. The log of the runner ends with what it said, which nobody would look for there.
fn no_sandbox(layout: &Layout, log: &str) -> Error {
    let log = fs::read(log).unwrap_or_default();
    let log = String::from_utf8_lossy(&log);
    let said: String = log.lines().next_back().unwrap_or_default().chars().take(200).collect();
    let why = format!(
        "bubblewrap did not start the runner's sandbox: '{said}'. An ordinary user needs user namespaces for it; \
         Ubuntu 23.10 and later allow them with an AppArmor profile, which docs/tasks.md has"
    );
    Error::unavailable(layout.instance().as_str(), why)
}

/// Ends the sandbox whose first process was noted.
#[derive(Clone, Copy, Debug)]
pub struct NotedSandbox;

#[async_trait]
impl Reaper for NotedSandbox {
    /// It needs only the kernel.
    async fn missing(&self) -> Option<String> {
        None
    }

    async fn end(&self, layout: &Layout) -> Result<(), Error> {
        end_sandbox(layout).await
    }
}
