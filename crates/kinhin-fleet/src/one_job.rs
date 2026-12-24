//! Remembers the accounts whose server cannot hold a strict runner to one job, so that `kinhin doctor`, which is another
//! process, can name them. `OneJobEnforcement.swift`: one empty file for each account.

use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};

/// The folder of these files, in that of the state.
pub(crate) const MARKS: &str = "one-job-unenforced";

/// The files.
pub(crate) struct OneJobMarks {
    os: Arc<dyn Os>,
    directory: PathBuf,
}

/// How a registration script begins the line that says that it started no runner because the server does not hold it to
/// one job (`RunnerBootstrap.oneJobRefusedNote` and its neighbour).
const REFUSAL: &str = "kinhin: isolation: strict starts no runner here: this server ";

/// The line in which a registration script says so.
pub(crate) fn refusal_in(stderr: &str) -> Option<&str> {
    stderr.lines().find(|line| line.starts_with(REFUSAL))
}

impl OneJobMarks {
    /// The files in `directory`, which is made when it is needed.
    pub(crate) fn new(os: Arc<dyn Os>, directory: PathBuf) -> Self {
        Self { os, directory }
    }

    /// Records what the server of `account` does. An account name is a plain file name.
    pub(crate) fn record(&self, account: &str, is_enforced: bool) -> Result<(), kinhin_core::Error> {
        let file = self.directory.join(account);
        if !is_enforced {
            return create_private_directory(&*self.os, &self.directory)
                .and_then(|()| write_private_file(&*self.os, &[], &file));
        }
        match self.os.remove_file(&file) {
            Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error.into()),
            _ => Ok(()),
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_testkit::os::{Call, FaultyOs};

    use super::*;

    #[test]
    fn the_refusal_is_the_whole_line_of_the_script() {
        let line = format!("{REFUSAL}ignores --ephemeral; upgrade it");
        assert_eq!(refusal_in(&format!("starting\n{line}\nbye")), Some(line.as_str()));
        assert_eq!(refusal_in("exit 1"), None);
    }

    /// `OneJobRunnerTests.testUnenforcedRegistrationIsRecordedForTheDoctorUntilAnEnforcedOne`.
    #[test]
    fn a_mark_stays_until_the_server_can() {
        let folder = tempfile::tempdir().unwrap();
        let directory = folder.path().join(MARKS);
        let os = Arc::new(FaultyOs::new());
        let marks = OneJobMarks::new(Arc::<FaultyOs>::clone(&os), directory.clone());
        let mark = directory.join("main");

        marks.record("main", true).unwrap();
        assert!(!directory.exists());
        marks.record("main", false).unwrap();
        assert!(mark.exists());

        os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
        assert!(marks.record("main", true).is_err());
        assert!(mark.exists());
        marks.record("main", true).unwrap();
        assert!(!mark.exists());
    }
}
