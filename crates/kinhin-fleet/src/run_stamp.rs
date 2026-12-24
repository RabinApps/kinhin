//! A file that is there while an engine runs a fleet. Ported from `FleetRunStamp.swift`; both engines read each other's
//! file (`docs/state-format.md`).

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;

/// Where Linux tells its boot id.
const LINUX_BOOT_ID: &str = "/proc/sys/kernel/random/boot_id";

/// Tells a daemon that starts after a crash that the fleet was running, so that it takes the fleet back even with
/// `autostart: false` and no instance is left alone.
///
/// The engine writes the file when it starts and removes it once a stop has removed the instances. It holds the id of this
/// boot, because a reboot ends every instance.
#[derive(Clone)]
pub struct RunStamp {
    file: PathBuf,
    boot_id: Option<String>,
    os: Arc<dyn Os>,
    log: Log,
}

impl RunStamp {
    /// The file `fleet-running` in `directory`, which is the support directory, not that of `fleet.json`. Without a
    /// `boot_id` (see [`boot_id`]) no file counts.
    #[must_use]
    pub fn new(directory: &Path, boot_id: Option<String>, os: Arc<dyn Os>, log: Log) -> Self {
        Self {
            file: directory.join("fleet-running"),
            boot_id,
            os,
            log,
        }
    }

    /// Whether a fleet ran earlier in this boot and was never stopped. A file that cannot be read counts as none.
    #[must_use]
    pub fn ran_this_boot(&self) -> bool {
        let stamped = fs::read_to_string(&self.file).ok();
        self.boot_id.is_some() && stamped == self.boot_id
    }

    /// The fleet runs.
    pub(crate) fn mark(&self) {
        let boot = self.boot_id.as_deref().unwrap_or_default();
        if let Err(error) = write_private_file(&*self.os, boot.as_bytes(), &self.file) {
            let text = format!("could not record that the fleet is running: {error}");
            self.log.warn("engine", &text);
        }
    }

    /// The fleet was stopped, and nothing is left running.
    pub(crate) fn clear(&self) {
        let removed = self.os.remove_file(&self.file);
        if let Err(error) = removed
            && error.kind() != io::ErrorKind::NotFound
        {
            let text = format!("could not record that the fleet stopped: {error}");
            self.log.warn("engine", &text);
        }
    }
}

/// The id of this boot, for [`RunStamp::new`]. `None` where the machine has none that can be read without a tool: on
/// macOS and Windows.
#[must_use]
pub fn boot_id() -> Option<String> {
    read_boot_id(Path::new(LINUX_BOOT_ID))
}

fn read_boot_id(file: &Path) -> Option<String> {
    fs::read_to_string(file).ok().map(|id| id.trim().to_owned())
}

#[cfg(test)]
mod tests {
    use kinhin_core::clock::SystemClock;
    use kinhin_core::log::LogOptions;
    use kinhin_core::redact::LogRedactor;
    use kinhin_testkit::os::{Call, FaultyOs};

    use super::*;

    /// `DaemonRestartTests.testTheRunStampOnlyCountsInTheBootThatWroteIt`
    #[test]
    fn a_stamp_only_counts_in_the_boot_that_wrote_it() {
        let folder = tempfile::tempdir().unwrap();
        let os = Arc::new(FaultyOs::new());
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::sink()));
        let stamp = |boot: Option<&str>| {
            let boot = boot.map(str::to_owned);
            RunStamp::new(folder.path(), boot, os.clone(), log.clone())
        };
        let first = stamp(Some("first"));
        assert!(!first.ran_this_boot());
        first.mark();
        assert_eq!(
            fs::read_to_string(folder.path().join("fleet-running")).unwrap(),
            "first"
        );
        assert!(first.ran_this_boot());
        assert!(!stamp(Some("after-reboot")).ran_this_boot());
        assert!(!stamp(None).ran_this_boot());

        // A file that cannot be removed stays, and the log says so.
        os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
        first.clear();
        assert!(first.ran_this_boot());
        first.clear();
        assert!(!first.ran_this_boot());
        first.clear();

        os.fail(Call::Rename, 1, io::ErrorKind::StorageFull);
        first.mark();
        assert!(!first.ran_this_boot());
        let logged = log.recent(10);
        let starts = [
            "could not record that the fleet stopped: ",
            "could not record that the fleet is running: ",
        ];
        assert_eq!(logged.len(), starts.len());
        assert!(
            logged
                .iter()
                .zip(starts)
                .all(|(entry, start)| entry.message.starts_with(start))
        );

        // Without a boot id there is a file, and it never counts.
        stamp(None).mark();
        assert!(folder.path().join("fleet-running").exists());
        assert!(!stamp(None).ran_this_boot());
    }

    #[test]
    fn the_boot_id_is_the_text_of_its_file() {
        let folder = tempfile::tempdir().unwrap();
        let file = folder.path().join("boot_id");
        assert_eq!(read_boot_id(&file), None);
        fs::write(&file, "b1c2\n").unwrap();
        assert_eq!(read_boot_id(&file).as_deref(), Some("b1c2"));
        assert_eq!(boot_id().is_some(), cfg!(target_os = "linux"));
    }
}
