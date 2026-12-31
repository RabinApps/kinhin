//! What a job says, line by line.

use std::collections::VecDeque;
use std::mem;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_core::redact::{ChunkedOutput, LogRedactor};
use kinhin_core::terminal::{Keep, TerminalSanitizer};
use kinhin_schema::rpc::{LibraryJobStatus, WorkflowTestStatus};

/// How much of the newest output is kept.
const MOST_LINES: usize = 2_000;
const MOST_BYTES: usize = 256 * 1024;
/// How much of a line is kept, in bytes.
const LINE: usize = 4 * 1024;

/// The newest lines of a job, masked and safe for a terminal. Older ones are dropped, and still count.
pub struct JobOutput {
    pub(super) redactor: Arc<LogRedactor>,
    /// A leaf lock, held only to add lines or to copy them.
    lines: Mutex<Lines>,
    /// How the test of a workflow goes, when it is one. A leaf lock too, held only to replace or to copy it.
    workflow: Mutex<Option<WorkflowTestStatus>>,
    /// How work with the image library goes, when it is that. The same kind of lock.
    library: Mutex<Option<LibraryJobStatus>>,
}

#[derive(Default)]
struct Lines {
    kept: VecDeque<String>,
    bytes: usize,
    /// How many there were.
    count: u64,
}

/// The lines that somebody has not seen yet.
#[derive(Debug, PartialEq, Eq)]
pub(crate) struct NewLines {
    /// How many of them are gone.
    pub(crate) dropped: u64,
    pub(crate) kept: Vec<String>,
    /// How many there were in all. The next question asks for those after this one.
    pub(crate) next: u64,
}

impl JobOutput {
    /// Output that `redactor` masks, of which there is none yet.
    #[must_use]
    pub fn new(redactor: Arc<LogRedactor>) -> Self {
        Self {
            redactor,
            lines: Mutex::default(),
            workflow: Mutex::default(),
            library: Mutex::default(),
        }
    }

    /// Adds `text`, which is whole.
    pub fn say(&self, text: &str) {
        let mut writer = OutputWriter::new(self);
        writer.append(text);
        writer.finish();
    }

    /// Tells how the test of a workflow goes by now.
    pub(super) fn show_workflow(&self, status: WorkflowTestStatus) {
        self.workflow().replace(status);
    }

    /// How the test of a workflow goes, when this is one.
    pub(super) fn workflow(&self) -> MutexGuard<'_, Option<WorkflowTestStatus>> {
        self.workflow.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Changes what is told about work with the image library.
    pub(super) fn show_library<T>(&self, change: impl FnOnce(&mut LibraryJobStatus) -> T) -> T {
        change(self.library().get_or_insert_default())
    }

    /// How work with the image library goes, when it is that.
    pub(super) fn library(&self) -> MutexGuard<'_, Option<LibraryJobStatus>> {
        self.library.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// The lines after the first `seen`.
    pub(crate) fn after(&self, seen: u64) -> NewLines {
        let lines = self.lines();
        let kept = u64::try_from(lines.kept.len()).unwrap_or(u64::MAX);
        let first = lines.count.saturating_sub(kept);
        let skipped = usize::try_from(seen.saturating_sub(first)).unwrap_or(usize::MAX);
        NewLines {
            dropped: first.saturating_sub(seen),
            kept: lines.kept.iter().skip(skipped).cloned().collect(),
            next: lines.count,
        }
    }

    fn push(&self, line: String) {
        let mut lines = self.lines();
        lines.bytes += line.len();
        lines.count += 1;
        lines.kept.push_back(line);
        while lines.kept.len() > MOST_LINES || lines.bytes > MOST_BYTES {
            let oldest = lines.kept.pop_front().unwrap_or_default();
            lines.bytes -= oldest.len();
        }
    }

    fn lines(&self) -> MutexGuard<'_, Lines> {
        self.lines.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

/// Adds the output of a program, which comes in pieces.
pub(super) struct OutputWriter<'a> {
    output: &'a JobOutput,
    sanitizer: TerminalSanitizer,
    masked: ChunkedOutput,
    /// The line that has not ended.
    line: String,
    /// It is longer than what is kept of it.
    is_cut: bool,
    /// After a carriage return: what comes next writes over the line, unless it is a line break.
    is_returned: bool,
}

impl<'a> OutputWriter<'a> {
    pub(super) fn new(output: &'a JobOutput) -> Self {
        Self {
            output,
            sanitizer: TerminalSanitizer::new(Keep {
                colors: false,
                carriage_returns: true,
            }),
            masked: ChunkedOutput::new(Arc::clone(&output.redactor)),
            line: String::new(),
            is_cut: false,
            is_returned: false,
        }
    }

    pub(super) fn append(&mut self, piece: &str) {
        // Escape sequences go first: a secret that one of them splits is whole again when it is looked for.
        let safe = self.sanitizer.append(piece);
        let masked = self.masked.append(&safe);
        self.add(&masked);
    }

    /// Adds what has no line break at its end.
    pub(super) fn finish(mut self) {
        let empty = ChunkedOutput::new(Arc::clone(&self.output.redactor));
        let rest = mem::replace(&mut self.masked, empty).finish();
        self.add(&rest);
        if !self.line.is_empty() {
            self.end_line();
        }
    }

    fn add(&mut self, masked: &str) {
        for character in masked.chars() {
            match character {
                '\n' => self.end_line(),
                '\r' => self.is_returned = true,
                _ => self.extend(character),
            }
        }
    }

    fn extend(&mut self, character: char) {
        if mem::take(&mut self.is_returned) {
            self.line.clear();
            self.is_cut = false;
        }
        if self.line.len() + character.len_utf8() <= LINE {
            self.line.push(character);
        } else {
            self.is_cut = true;
        }
    }

    fn end_line(&mut self) {
        self.is_returned = false;
        let mut line = mem::take(&mut self.line);
        if mem::take(&mut self.is_cut) {
            line.push('…');
        }
        self.output.push(line);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn output(secrets: &[&str]) -> JobOutput {
        let redactor = LogRedactor::new().unwrap();
        for secret in secrets {
            redactor.register_secret(secret);
        }
        JobOutput::new(Arc::new(redactor))
    }

    fn written(secrets: &[&str], pieces: &[&str]) -> Vec<String> {
        let output = output(secrets);
        let mut writer = OutputWriter::new(&output);
        for piece in pieces {
            writer.append(piece);
        }
        writer.finish();
        output.after(0).kept
    }

    #[test]
    fn a_line_is_what_a_terminal_would_show() {
        assert_eq!(written(&[], &["a", "b\nc\r\n\n", "d"]), ["ab", "c", "", "d"]);
        // Of a progress bar only the last state is of use.
        assert_eq!(written(&[], &["10%\r20", "%\r\rdone\nnext\r"]), ["done", "next"]);
        assert_eq!(
            written(&[], &["\u{1b}[31mred\u{1b}[0m \u{1b}]0;title\u{7}\n"]),
            ["red "]
        );
        assert_eq!(written(&[], &[]), [""; 0]);
    }

    #[test]
    fn no_piece_of_a_secret_is_kept() {
        let secret = "hunter2-hunter2";
        let pieces = [
            "the token is hunter2-",
            "\u{1b}[1mhun",
            "ter2, yes\n",
            "hunter2-hunter2",
        ];
        assert_eq!(
            written(&[secret], &pieces),
            ["the token is [REDACTED], yes", "[REDACTED]"]
        );
        let output = output(&[secret]);
        output.say("x hunter2-hunter2\ny");
        assert_eq!(output.after(0).kept, ["x [REDACTED]", "y"]);
    }

    #[test]
    fn a_long_line_is_cut_at_a_character() {
        let long = format!("a{}\nb\n", "é".repeat(LINE));
        let lines = written(&[], &[&long]);
        assert_eq!(lines[0].len(), LINE - 1 + '…'.len_utf8());
        assert!(lines[0].ends_with("é…"));
        assert_eq!(lines[1], "b");
        // What writes over it starts anew.
        assert_eq!(
            written(&[], &[&format!("{}\rshort\n", "x".repeat(LINE + 1))]),
            ["short"]
        );
    }

    #[test]
    fn whoever_is_behind_learns_how_many_lines_are_gone() {
        let output = output(&[]);
        for number in 1..=MOST_LINES + 10 {
            output.say(&number.to_string());
        }
        let next = u64::try_from(MOST_LINES + 10).unwrap();
        let behind = output.after(3);
        assert_eq!((behind.dropped, behind.next, behind.kept.len()), (7, next, MOST_LINES));
        assert_eq!(behind.kept[0], "11");
        let new = output.after(next - 1);
        assert_eq!((new.dropped, new.kept), (0, vec![next.to_string()]));
        for seen in [next, u64::MAX] {
            let none = output.after(seen);
            assert_eq!((none.dropped, none.kept.len(), none.next), (0, 0, next));
        }
    }

    #[test]
    fn output_without_end_stays_small() {
        let output = output(&[]);
        for _ in 0..200 {
            output.say(&"x".repeat(LINE));
        }
        let all = output.after(0);
        assert_eq!((all.kept.len(), all.dropped), (MOST_BYTES / LINE, 200 - 64));
    }
}
