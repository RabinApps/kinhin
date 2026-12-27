//! Seatbelt around the runner: how it is started, and how what is in there is found again. `OutsideRunnerReaper`.
//!
//! No process leaves its sandbox, so what a process may read tells whether it is one of the runner: those of an instance may
//! read its one marker and not its other one. Only `kinhin-macos-helper` can ask macOS that.

use std::io;
use std::path::Path;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::macos_helper::MacHelper;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;

use crate::Error;
use crate::layout::Layout;
use crate::process_table::ProcessIdentity;
use crate::program::java_arguments;
use crate::seatbelt::{environment, launcher_arguments, profile};
use crate::unix::cage::{Cage, Contents, Launch, Reaper};
use crate::unix::sockets::Listener;

/// Holds the runners in with Seatbelt.
pub struct MacCage {
    /// [`LAUNCHER`](crate::seatbelt::LAUNCHER).
    pub launcher: String,
    /// The name of this user, which the runner runs as.
    pub user: String,
    /// The files.
    pub os: Arc<dyn Os>,
}

#[async_trait]
impl Cage for MacCage {
    /// The markers. They are there before any process of the runner: a path that does not exist is denied to every one.
    fn prepare(&self, layout: &Layout) -> Result<(), Error> {
        let mut markers = [layout.outside_marker(), layout.inside_marker()].into_iter();
        let made = markers.try_for_each(|marker| write_private_file(self.os.as_ref(), &[], Path::new(&marker)));
        made.map_err(Error::from)
    }

    fn listen(&self, _layout: &Layout) -> io::Result<(Listener, u16)> {
        Listener::loopback()
    }

    fn launch(&self, contents: Contents<'_>) -> Result<Launch, Error> {
        let Contents {
            layout,
            program,
            credential,
            relay_port,
        } = contents;
        let profile = profile(layout, program, credential.folder(), relay_port)?;
        write_private_file(self.os.as_ref(), profile.as_bytes(), Path::new(&layout.profile()))?;
        let java = java_arguments(layout, program, credential, relay_port);
        Ok(Launch {
            program: self.launcher.clone(),
            arguments: launcher_arguments(layout, program, java),
            environment: environment(layout, &self.user),
            leads_group: true,
        })
    }

    /// The markers find it. The launcher becomes Java itself.
    async fn hold(
        &self,
        _layout: &Layout,
        _launcher: &ProcessIdentity,
        _log: &str,
    ) -> Result<Option<ProcessIdentity>, Error> {
        Ok(None)
    }
}

/// Ends the processes that the markers of an instance tell.
pub struct MarkedRuns {
    /// Asks macOS.
    pub helper: Arc<dyn MacHelper>,
}

#[async_trait]
impl Reaper for MarkedRuns {
    async fn missing(&self) -> Option<String> {
        self.helper.ping().await.err().map(|error| error.to_string())
    }

    async fn end(&self, layout: &Layout) -> Result<(), Error> {
        let (inside, outside) = (layout.inside_marker(), layout.outside_marker());
        let (inside, outside) = (Path::new(&inside), Path::new(&outside));
        // No runner was started without both.
        if !inside.exists() || !outside.exists() {
            return Ok(());
        }
        let ended = self.helper.end_run(inside, outside).await;
        ended.map(|_| ()).map_err(|error| Error::Step(error.to_string()))
    }
}
