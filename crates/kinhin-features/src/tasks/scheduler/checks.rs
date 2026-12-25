//! What came out of the checks since the daemon started, for whoever asks with the id of one.

use std::collections::VecDeque;
use std::sync::Arc;

use crate::tasks::CheckReport;

/// How many checks are known. A client asks for its report every second, so an old one has been read.
const KNOWN: usize = 32;

/// How far a check is.
#[derive(Clone, Debug, PartialEq)]
pub enum CheckProgress {
    /// There is no such check, or not any more. One that broke off is gone too.
    Unknown,
    /// It goes on.
    Running,
    /// It is over.
    Done(Arc<CheckReport>),
}

/// The checks, the oldest first.
#[derive(Default)]
pub(super) struct Checks(VecDeque<(String, Option<Arc<CheckReport>>)>);

impl Checks {
    pub(super) fn start(&mut self, run: &str) {
        self.0.push_back((run.to_owned(), None));
        // One that goes on is needed, however many there are.
        let oldest = self.0.iter().position(|(_, report)| report.is_some());
        oldest
            .filter(|_| self.0.len() > KNOWN)
            .and_then(|oldest| self.0.remove(oldest));
    }

    pub(super) fn finish(&mut self, report: CheckReport) {
        let report = Arc::new(report);
        for (run, slot) in &mut self.0 {
            if *run == report.run_id {
                *slot = Some(Arc::clone(&report));
            }
        }
    }

    /// Forgets a check without a report.
    pub(super) fn give_up(&mut self, run: &str) {
        self.0.retain(|(known, report)| known != run || report.is_some());
    }

    pub(super) fn progress(&self, run: &str) -> CheckProgress {
        let check = self.0.iter().find(|(known, _)| known == run);
        check.map_or(CheckProgress::Unknown, |(_, report)| {
            report.clone().map_or(CheckProgress::Running, CheckProgress::Done)
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tasks::RunStatus;
    use crate::tasks::samples::{NOON, date};

    #[test]
    fn the_oldest_report_goes_first_and_a_check_that_goes_on_stays() {
        let report = |run: usize| CheckReport {
            task: "t".to_owned(),
            run_id: run.to_string(),
            checked_at: date(NOON).into(),
            tools: Vec::new(),
            run_status: RunStatus::Succeeded,
            run_reason: None,
            run_exit_code: Some(0),
            log_tail: String::new(),
        };
        let mut checks = Checks::default();
        for run in 0..KNOWN {
            checks.start(&run.to_string());
            if run != 0 {
                checks.finish(report(run));
            }
        }
        assert_eq!(checks.progress("0"), CheckProgress::Running);
        assert_eq!(checks.progress("1"), CheckProgress::Done(Arc::new(report(1))));
        checks.start("new");
        assert_eq!(checks.progress("1"), CheckProgress::Unknown);
        checks.give_up("0");
        checks.give_up("2");
        assert_eq!(checks.progress("0"), CheckProgress::Unknown);
        assert_eq!(checks.progress("2"), CheckProgress::Done(Arc::new(report(2))));
    }
}
