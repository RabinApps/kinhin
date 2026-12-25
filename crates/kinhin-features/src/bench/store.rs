//! The reports on the disk: `bench/results-<date>-<end of the id>.json`, which Swift's kinhin writes and reads too.
//! `BenchmarkReportStore`.

use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use jiff::Timestamp as Moment;
use jiff::tz::TimeZone;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::Timestamp;
use kinhin_domain::bench::BenchmarkReport;

use super::{BenchError, COMPONENT};

/// How many reports are kept.
const KEPT: usize = 20;
/// The largest report that is read. A thorough one has some hundred kilobytes.
const LARGEST: u64 = 16 * 1024 * 1024;
/// How many characters at the end of the id of a run tell it from others.
const SHORT: usize = 4;

/// The history of benchmarks.
#[derive(Clone)]
pub struct Reports {
    folder: PathBuf,
    os: Arc<dyn Os>,
    log: Log,
}

/// The date in the name of a run and of its report: that of this machine, as in Swift.
pub(super) fn stamp(date: Timestamp, zone: &TimeZone) -> String {
    let moment = Moment::from_duration(jiff::SignedDuration::from_secs_f64(date.unix_seconds()));
    let local = zone.to_datetime(moment.unwrap_or(Moment::UNIX_EPOCH));
    local.strftime("%Y%m%d-%H%M%S").to_string()
}

/// The end of `run_id`.
pub(super) fn short(run_id: &str) -> String {
    let skipped = run_id.chars().count().saturating_sub(SHORT);
    run_id.chars().skip(skipped).collect()
}

impl Reports {
    /// Those in `folder`, which is not there before the first.
    #[must_use]
    pub fn new(folder: PathBuf, os: Arc<dyn Os>, log: Log) -> Self {
        Self { folder, os, log }
    }

    /// Where the report of a run is.
    #[must_use]
    pub fn path(&self, report: &BenchmarkReport) -> PathBuf {
        let date = stamp(report.started_at.timestamp(), &TimeZone::system());
        // The id comes from the file itself, so it could be anything.
        let end = short(&report.run_id).replace(['/', '\\'], "-");
        self.folder.join(format!("results-{date}-{end}.json"))
    }

    /// Writes `report`, and removes the oldest ones.
    ///
    /// # Errors
    /// [`BenchError::Disk`] when the disk refuses it.
    pub fn write(&self, report: &BenchmarkReport) -> Result<PathBuf, BenchError> {
        let path = self.path(report);
        // The keys of a `Value` are sorted, as in Swift. A report has no number that JSON does not.
        let text = format!("{:#}", serde_json::json!(report));
        let written = create_private_directory(&*self.os, &self.folder)
            .and_then(|()| write_private_file(&*self.os, text.as_bytes(), &path));
        written.map_err(|error| BenchError::Disk {
            what: "its report",
            why: error.to_string(),
        })?;
        for (old, _) in self.found().into_iter().skip(KEPT) {
            if let Err(error) = self.os.remove_file(&old) {
                let text = format!("removing the old report {} failed: {error}", old.display());
                self.log.warn(COMPONENT, &text);
            }
        }
        Ok(path)
    }

    /// Every report, the newest first. A file that is none is left out.
    #[must_use]
    pub fn list(&self) -> Vec<BenchmarkReport> {
        self.found().into_iter().map(|(_, report)| report).collect()
    }

    /// The report of the run `run_id`. The id is only compared with those in the reports: it is never part of a path.
    ///
    /// # Errors
    /// [`BenchError::UnknownRun`]
    pub fn find(&self, run_id: &str) -> Result<BenchmarkReport, BenchError> {
        let found = self.list().into_iter().find(|report| report.run_id == run_id);
        found.ok_or_else(|| BenchError::UnknownRun(run_id.to_owned()))
    }

    fn found(&self) -> Vec<(PathBuf, BenchmarkReport)> {
        let names = self.os.read_dir(&self.folder).unwrap_or_default();
        let paths = names.into_iter().filter(is_report).map(|name| self.folder.join(name));
        let mut found: Vec<_> = paths.filter_map(|path| Some((read(&*self.os, &path)?, path))).collect();
        found.sort_by_key(|(report, _)| std::cmp::Reverse(report.started_at.timestamp()));
        found.into_iter().map(|(report, path)| (path, report)).collect()
    }
}

fn is_report(name: &OsString) -> bool {
    let name = Path::new(name);
    let is_json = name.extension().is_some_and(|extension| extension == "json");
    is_json && name.to_string_lossy().starts_with("results-")
}

fn read(os: &dyn Os, path: &Path) -> Option<BenchmarkReport> {
    let bytes = read_bounded(os, path, LARGEST).ok()?;
    serde_json::from_slice(&bytes).ok()
}

#[cfg(test)]
mod tests {
    use std::io;

    use kinhin_domain::bench::BenchmarkOutcome;
    use kinhin_testkit::os::{Call, FaultyOs};

    use super::*;
    use crate::bench::samples::{report, suite};
    use crate::tasks::samples::{lines, log, redactor};

    struct Rig {
        folder: tempfile::TempDir,
        os: Arc<FaultyOs>,
        reports: Reports,
    }

    impl Rig {
        fn new() -> Self {
            let folder = tempfile::tempdir().unwrap();
            let os = Arc::new(FaultyOs::new());
            let reports = Reports::new(folder.path().join("bench"), os.clone(), log(&redactor()));
            Self { folder, os, reports }
        }
    }

    /// The report of a run that began `minute` minutes after nine.
    fn at(minute: u32) -> BenchmarkReport {
        let mut report = report(vec![suite("boot", BenchmarkOutcome::Ran)]);
        report.run_id = format!("bench-20270115-0900{minute:02}-{minute:04x}");
        let date = Timestamp::parse_iso8601(&format!("2027-01-15T09:{minute:02}:00Z")).unwrap();
        report.started_at = date.into();
        report
    }

    #[test]
    fn the_newest_reports_are_kept_and_found_by_their_id() {
        let rig = Rig::new();
        assert!(rig.reports.list().is_empty());
        for minute in 0..22 {
            let path = rig.reports.write(&at(minute)).unwrap();
            assert!(path.is_file(), "{minute}");
        }
        let listed = rig.reports.list();
        assert_eq!(listed.len(), 20);
        assert_eq!((&listed[0], &listed[19]), (&at(21), &at(2)));
        assert_eq!(rig.reports.find(&at(7).run_id), Ok(at(7)));
        for unknown in [at(0).run_id.as_str(), "../bench", ""] {
            let refused = rig.reports.find(unknown).unwrap_err();
            assert_eq!(refused.to_string(), format!("no benchmark run '{unknown}'"));
        }
    }

    /// As `JSONEncoder` of Swift writes it: with a space before the colon, and empty arrays on lines of their own.
    #[test]
    fn a_report_of_swift_is_read_and_other_files_are_not() {
        let rig = Rig::new();
        let folder = rig.folder.path().join("bench");
        std::fs::create_dir(&folder).unwrap();
        let swift = include_str!("samples/swift-report.json");
        std::fs::write(folder.join("results-20270115-090000-a3f1.json"), swift).unwrap();
        std::fs::write(folder.join("results-20270115-090000-beef.json"), "{}").unwrap();
        std::fs::write(folder.join("results-20270115-090000-a3f1.txt"), swift).unwrap();
        std::fs::write(folder.join("other.json"), swift).unwrap();
        std::fs::create_dir(folder.join("results-x.json")).unwrap();
        let [report] = rig.reports.list().try_into().unwrap();
        assert_eq!(report.run_id, "bench-20270115-090000-a3f1");
        assert_eq!(report.suites.len(), 2);
        let path = rig.reports.write(&report).unwrap();
        let (ours, theirs): (serde_json::Value, serde_json::Value) = (
            serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap(),
            serde_json::from_str(swift).unwrap(),
        );
        assert_eq!(ours, theirs);
    }

    #[test]
    fn a_disk_that_refuses_is_named() {
        let rig = Rig::new();
        rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
        let refused = rig.reports.write(&at(1)).unwrap_err().to_string();
        assert!(
            refused.starts_with("the benchmark cannot write its report: "),
            "{refused}"
        );
        for minute in 0..20 {
            rig.reports.write(&at(minute)).unwrap();
        }
        rig.os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
        rig.reports.write(&at(30)).unwrap();
        let logged = lines(&rig.reports.log);
        assert!(logged[0].starts_with("removing the old report "), "{logged:?}");
    }

    #[test]
    fn a_name_has_the_date_of_this_machine_and_no_folder() {
        let date = Timestamp::parse_iso8601("2026-07-01T00:00:00Z").unwrap();
        let berlin = TimeZone::posix("CET-1CEST,M3.5.0,M10.5.0/3").unwrap();
        assert_eq!(stamp(date, &berlin), "20260701-020000");
        let mut odd = at(1);
        odd.run_id = "x/..\\".to_owned();
        let path = Rig::new().reports.path(&odd);
        assert!(path.display().to_string().ends_with("--..-.json"));
        assert_eq!((short("bench-a3f1"), short("é1")), ("a3f1".to_owned(), "é1".to_owned()));
    }
}
