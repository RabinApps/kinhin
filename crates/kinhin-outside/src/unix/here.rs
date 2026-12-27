//! What this system holds a runner in with. The rest of `unix` gets it as values, so that a test gives it others.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::command::CommandRunner;
use kinhin_core::log::Log;
#[cfg(not(target_os = "linux"))]
use kinhin_core::macos_helper::HelperProcess;
use kinhin_core::os::Os;
use kinhin_domain::StepEnvironmentKind;

use super::cage::{Disks, Keeping, Reaper};
use crate::Error;
use crate::prerequisite::Find;

/// The programs of this machine and what runs them.
#[derive(Clone)]
pub struct Programs {
    /// Finds them.
    pub find: Arc<Find>,
    /// Runs them to their end.
    pub commands: Arc<dyn CommandRunner>,
    /// This program, beside which `kinhin-macos-helper` is on a Mac.
    pub kinhin: PathBuf,
    /// The name of this user.
    pub user: String,
    /// The files.
    pub os: Arc<dyn Os>,
    /// The log.
    pub log: Log,
}

#[cfg(target_os = "linux")]
impl Programs {
    /// Ends what is left of a runner.
    #[must_use]
    pub fn reaper(&self) -> Arc<dyn Reaper> {
        Arc::new(crate::linux::cage::NotedSandbox)
    }

    /// Makes the disks of the instances.
    #[must_use]
    pub fn disks(&self) -> Arc<dyn Disks> {
        use crate::linux::volume::{FuseDisks, SystemMounts, VolumeTools};

        Arc::new(FuseDisks {
            tools: VolumeTools::of_machine(&*self.find),
            runner: Arc::clone(&self.commands),
            mounts: Arc::new(SystemMounts),
        })
    }

    /// All that a helper needs for the runner of the instance `id`.
    ///
    /// # Errors
    /// A program is not there, and which.
    pub fn keeping(&self, id: &str) -> Result<Keeping, Error> {
        // bubblewrap is told what a file is, not what leads to it.
        let real = |name: &str| {
            let path = (self.find)(name).and_then(|path| std::fs::canonicalize(path).ok());
            let path = path.map(|path| path.to_string_lossy().into_owned());
            path.ok_or_else(|| Error::unavailable(id, format!("{name} is not installed on this host")))
        };
        let cage = crate::linux::cage::LinuxCage {
            bubblewrap: real("bwrap")?,
            socat: real("socat")?,
            os: Arc::clone(&self.os),
            patience: std::time::Duration::from_secs(10),
        };
        Ok(Keeping {
            cage: Arc::new(cage),
            reaper: self.reaper(),
            disks: self.disks(),
        })
    }

    /// What is missing for a runner that is installed in `program`, with the command that helps. Blocks.
    #[must_use]
    pub fn lacks(&self, _steps: StepEnvironmentKind, program: &Path) -> Option<String> {
        /// Where FUSE has its settings.
        const FUSE_SETTINGS: &str = "/etc/fuse.conf";
        use crate::linux::confine;
        use crate::prerequisite::{Machine, missing};

        let machine = Machine {
            find: &*self.find,
            fuse_settings: std::fs::read_to_string(FUSE_SETTINGS).ok(),
            has_landlock: confine::is_available(),
            has_runner: program.join(crate::program::JAVA).is_file(),
        };
        missing(&machine)
    }
}

#[cfg(not(target_os = "linux"))]
impl Programs {
    /// Ends what is left of a runner.
    #[must_use]
    pub fn reaper(&self) -> Arc<dyn Reaper> {
        let helper = Arc::new(HelperProcess::beside(&self.kinhin, Arc::clone(&self.commands)));
        Arc::new(crate::mac::cage::MarkedRuns { helper })
    }

    /// Makes the disks of the instances.
    #[must_use]
    pub fn disks(&self) -> Arc<dyn Disks> {
        let disks = crate::mac::volume::MacDisks::new(Arc::clone(&self.commands), self.log.clone());
        Arc::new(disks)
    }

    /// All that a helper needs for the runner of the instance `_id`.
    ///
    /// # Errors
    /// None on a Mac, where the programs are parts of the system.
    pub fn keeping(&self, _id: &str) -> Result<Keeping, Error> {
        let cage = crate::mac::cage::MacCage {
            launcher: crate::seatbelt::LAUNCHER.to_owned(),
            user: self.user.clone(),
            os: Arc::clone(&self.os),
        };
        Ok(Keeping {
            cage: Arc::new(cage),
            reaper: self.reaper(),
            disks: self.disks(),
        })
    }

    /// What is missing for a runner that is installed in `program` and whose steps run in guests of the kind `steps`, with
    /// the command that helps. Blocks.
    #[must_use]
    pub fn lacks(&self, steps: StepEnvironmentKind, program: &Path) -> Option<String> {
        let runner = crate::mac::installed(program);
        crate::prerequisite::missing_on_mac(steps, &*self.find, runner, &program.to_string_lossy())
    }
}
