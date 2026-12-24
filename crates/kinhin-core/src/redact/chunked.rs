//! Masking output that arrives in pieces.

use std::ops::Range;
use std::sync::Arc;

use kinhin_domain::Redactor;

use super::LogRedactor;
use super::matcher::replace_with_marker;

/// A line this long is shown without waiting for its end, in bytes.
const LINE_LIMIT: usize = 64 * 1024;

/// Masks output that arrives in chunks, where a secret can be split between two of them.
///
/// Text is held until its line is complete, and for longer while it ends in what could be the start of a known secret.
/// What is held stays bounded by the line limit and the longest secret, whatever the output is.
pub struct ChunkedOutput {
    redactor: Arc<LogRedactor>,
    pending: Vec<u8>,
    /// How many bytes at the start of `pending` were already shown as part of a mask. They are kept to match what
    /// follows them.
    masked: usize,
}

impl ChunkedOutput {
    /// Output of which nothing has arrived.
    #[must_use]
    pub const fn new(redactor: Arc<LogRedactor>) -> Self {
        Self {
            redactor,
            pending: Vec::new(),
            masked: 0,
        }
    }

    /// Takes the next chunk, and returns the masked text that is now safe to show. It may be empty.
    pub fn append(&mut self, chunk: &str) -> String {
        self.pending.extend(chunk.bytes());
        let is_over_limit = self.pending.len() > LINE_LIMIT;
        let end = self.pending.len();
        if self.line_end(end) == 0 && !is_over_limit {
            return String::new();
        }
        let found = self.redactor.occurrences(&self.pending);
        // Nothing from the start of a secret that has only partly arrived.
        let mut cut = self.cut_before(found.partial, is_over_limit);
        // Nor a part of a whole one. One that starts the buffer and runs past the cut of an over-long line (overlapping
        // copies without end) is masked now, and the bytes still needed are kept.
        while let Some(range) = found.ranges.iter().find(|range| range.start < cut && cut < range.end) {
            let earlier = self.cut_before(range.start, is_over_limit);
            if earlier == 0 && is_over_limit {
                break;
            }
            cut = earlier;
        }
        self.take(cut, &found.ranges)
    }

    /// What is still held, masked. Call it when the output has ended.
    #[must_use]
    pub fn finish(mut self) -> String {
        let found = self.redactor.occurrences(&self.pending);
        self.take(self.pending.len(), &found.ranges)
    }

    /// Removes the first `cut` bytes and returns them masked, without what an earlier mask covered.
    fn take(&mut self, cut: usize, ranges: &[Range<usize>]) -> String {
        let mut start = self.masked.min(cut);
        let mut covered = self.masked.saturating_sub(cut);
        let mut inside = Vec::new();
        for range in ranges.iter().filter(|range| range.start < cut) {
            let end = range.end.min(cut);
            if range.start < self.masked {
                // It goes on with what the last mask stood for.
                start = start.max(end);
            } else {
                inside.push(range.start - start..end - start);
            }
            covered = covered.max(range.end.saturating_sub(cut));
        }
        let taken: Vec<u8> = self.pending.drain(..cut).skip(start).collect();
        self.masked = covered;
        let shown = replace_with_marker(&inside, &taken);
        self.redactor.redact(&String::from_utf8_lossy(&shown))
    }

    /// The end of the last line before `end`; `end` itself in a line over the limit.
    fn cut_before(&self, end: usize, is_over_limit: bool) -> usize {
        let line = self.line_end(end);
        if line == 0 && is_over_limit { end } else { line }
    }

    /// The offset just past the last line break before `end`, or 0.
    fn line_end(&self, end: usize) -> usize {
        let mut before = self.pending.iter().take(end);
        before
            .rposition(|byte| matches!(byte, b'\n' | b'\r'))
            .map_or(0, |index| index + 1)
    }
}
