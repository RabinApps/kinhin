//! The stream of the script in an instance, sorted by the files it comes from. `GuestLogBuffer`.
//!
//! All of it is written by a job, so nothing in it is taken for granted.

use std::collections::BTreeSet;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Redactor, Timestamp};

use super::Wanted;

/// Starts a line of the script itself.
const MARK: char = '\u{1e}';
const PAGE: &str = "KINHIN-STEP ";
/// The longest such line, in bytes. The script's are shorter than half of it, so whatever is longer is output.
const LONGEST_HEADER: usize = 256;
/// The longest line that is held until it ends, in bytes. A longer one is filed in pieces.
const LONGEST_LINE: usize = 16 * 1_024;

/// One file of a runner: one step on GitHub, one task on Gitea.
struct Page {
    /// Which stream it is from, and its number there: each stream counts from 1.
    key: (u64, u64),
    runner: usize,
    /// The job, when the script says.
    job: Option<String>,
    /// When something was added last, on the clock of this host.
    updated: Timestamp,
    text: String,
    /// The last line while it has not ended.
    unfinished: String,
}

impl Page {
    const fn size(&self) -> usize {
        self.text.len() + self.unfinished.len()
    }
}

/// The output of one instance. The last page is the one that is written now.
pub(super) struct Pages {
    /// In the order they were written to last.
    written: Vec<Page>,
    stream: u64,
    /// The start of a header whose end has not arrived.
    pending: String,
    limit: usize,
}

impl Pages {
    /// Keeps up to `limit` bytes for each runner.
    pub(super) const fn new(limit: usize) -> Self {
        Self {
            written: Vec::new(),
            stream: 0,
            pending: String::new(),
            limit,
        }
    }

    /// What follows is another stream. A header the last one did not finish is dropped.
    pub(super) fn begin_stream(&mut self) {
        self.stream += 1;
        self.pending.clear();
    }

    /// Files the next piece of the stream.
    pub(super) fn append(&mut self, chunk: &str, now: Timestamp, redactor: &LogRedactor) {
        let received = std::mem::take(&mut self.pending) + chunk;
        let mut rest = received.as_str();
        while let Some((before, after)) = rest.split_once(MARK) {
            self.file(before, now, redactor);
            rest = if let Some((header, after)) = after.split_once('\n') {
                self.open(header, now);
                after
            } else if after.len() <= LONGEST_HEADER {
                self.pending = format!("{MARK}{after}");
                ""
            } else {
                after
            };
        }
        self.file(rest, now, redactor);
        self.trim();
    }

    /// Goes on with the page `header` names: `KINHIN-STEP <number> [<runner> [<job>]]`. Any other line is dropped.
    fn open(&mut self, header: &str, now: Timestamp) {
        let mut fields = header.strip_prefix(PAGE).unwrap_or_default().split_whitespace();
        let Some(number) = fields.next().and_then(|number| number.parse().ok()) else {
            return;
        };
        let runner = fields.next().and_then(|runner| runner.parse().ok()).unwrap_or(1);
        let job = fields.next().map(str::to_owned);
        let key = (self.stream, number);
        if let Some(index) = self.written.iter().position(|page| page.key == key) {
            let page = self.written.remove(index);
            self.written.push(page);
            return;
        }
        let previous = self.written.iter().rfind(|page| page.runner == runner);
        let is_next_job = previous.is_some_and(|page| job.is_some() && page.job != job);
        if is_next_job {
            self.written.retain(|page| page.runner != runner);
        }
        self.written.push(Page {
            key,
            runner,
            job,
            updated: now,
            text: String::new(),
            unfinished: String::new(),
        });
    }

    /// Adds `text` to the current page. Without one it belongs nowhere.
    fn file(&mut self, text: &str, now: Timestamp, redactor: &LogRedactor) {
        let Some(page) = self.written.last_mut().filter(|_| !text.is_empty()) else {
            return;
        };
        page.updated = now;
        page.unfinished.push_str(text);
        let held = std::mem::take(&mut page.unfinished);
        let mut rest = held.as_str();
        while let Some((line, after)) = rest.split_once('\n') {
            page.text += &line_of(line, redactor);
            rest = after;
        }
        while rest.len() > LONGEST_LINE {
            let longest = rest.split_at(rest.floor_char_boundary(LONGEST_LINE)).0;
            // A piece that ends in a secret would leave two halves that nothing recognises. One that is all secret so far
            // waits, for no longer than the secret is.
            let end = redactor.showable(longest);
            if end == 0 {
                break;
            }
            let (piece, after) = rest.split_at(end);
            page.text += &line_of(piece, redactor);
            rest = after;
        }
        rest.clone_into(&mut page.unfinished);
    }

    /// Drops the oldest output of each runner that has too much, so that none costs another its own.
    fn trim(&mut self) {
        let runners: BTreeSet<_> = self.written.iter().map(|page| page.runner).collect();
        for runner in runners {
            let own = || self.written.iter().filter(|page| page.runner == runner);
            let mut excess = own().map(Page::size).sum::<usize>().saturating_sub(self.limit);
            let mut left = own().count();
            self.written.retain_mut(|page| {
                if page.runner != runner || excess == 0 {
                    return true;
                }
                let is_only = left == 1;
                left -= 1;
                if is_only {
                    let cut = page.text.ceil_char_boundary(excess);
                    page.text.drain(..cut);
                } else {
                    excess = excess.saturating_sub(page.size());
                }
                is_only
            });
        }
    }

    /// The output that is `wanted`, a blank line between two pages. The line that has not ended is masked too, and
    /// ends in front of a secret that has only partly arrived.
    pub(super) fn text(&self, wanted: Wanted, redactor: &LogRedactor) -> String {
        let is_wanted = |page: &&Page| {
            wanted.runner.is_none_or(|runner| page.runner == runner)
                && wanted.since.is_none_or(|since| page.updated >= since)
        };
        let count = if wanted.only_current { 1 } else { usize::MAX };
        let mut texts: Vec<_> = self
            .written
            .iter()
            .rev()
            .filter(is_wanted)
            .take(count)
            .map(|page| {
                let unfinished = page.unfinished.split_at(redactor.showable(&page.unfinished)).0;
                format!("{}{}", page.text, masked(unfinished, redactor))
            })
            .collect();
        texts.reverse();
        texts.join("\n")
    }
}

/// `line` with its end, [`masked`].
fn line_of(line: &str, redactor: &dyn Redactor) -> String {
    masked(line.strip_suffix('\r').unwrap_or(line), redactor) + "\n"
}

/// `line` without the date the runner puts first, without control characters and with secrets masked. Tabs, carriage
/// returns and escape sequences stay for [`clean`](super::clean).
fn masked(line: &str, redactor: &dyn Redactor) -> String {
    let is_kept = |char: &char| !char.is_control() || matches!(char, '\t' | '\r' | '\u{1b}');
    let text: String = without_date(line).chars().filter(is_kept).collect();
    redactor.redact(&text)
}

/// `line` without a date such as `2026-12-01T10:00:00.1234567Z ` at its start.
fn without_date(line: &str) -> &str {
    let Some((date, rest)) = line.split_once("Z ") else {
        return line;
    };
    let shape: String = date
        .chars()
        .take(11)
        .map(|char| if char.is_ascii_digit() { '0' } else { char })
        .collect();
    let mut time = date.chars().skip(11);
    let is_time = time.all(|char| char.is_ascii_digit() || matches!(char, ':' | '.'));
    let is_date = shape == "0000-00-00T" && date.len() > shape.len() && is_time;
    if is_date { rest } else { line }
}

#[cfg(test)]
mod tests;
