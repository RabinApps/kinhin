//! Where the `runs-on:` of a job is in the text of its workflow, and how another one gets there.
//! `WorkflowRouteEditor.applyLabelEdit`, which looks at lines and indentation instead.

use std::collections::BTreeMap;
use std::ops::Range;

use granit_parser::{Event, Parser, StructureStyle};

use super::super::yaml::options;

/// The keys on the way to the value.
const JOBS: &str = "jobs";
const KEY: &str = "runs-on";

/// Where the value of `runs-on:` is, in bytes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Place {
    /// Where its key ends.
    key_end: usize,
    value: Range<usize>,
    /// It is a list with one item on each line.
    is_block: bool,
}

/// A part of the text, and what comes there instead.
pub(super) type Splice = (Range<usize>, String);

/// The place in each job of `text`, by its id. A job is missing when its `runs-on:` is not written in it, but comes from an
/// alias.
pub(super) fn places(text: &str) -> BTreeMap<String, Place> {
    let mut walk = Walk::default();
    // The whole text was read before, so there is no error in it.
    for (event, span) in Parser::new_from_str_with_options(text, options()).flatten() {
        // Of a text that is in memory they are always known.
        let [start, end] = [span.start, span.end].map(|marker| marker.byte_offset().unwrap_or_default());
        walk.take(&event, start..end);
    }
    walk.found
}

/// A collection that is not complete yet.
struct Level {
    is_mapping: bool,
    /// The key that was read last. `None` when it is no text.
    key: Option<String>,
    key_end: usize,
    /// The next node is the value of `key`.
    wants_value: bool,
}

#[derive(Default)]
struct Walk {
    levels: Vec<Level>,
    /// The job whose list is being read.
    open: Option<(String, Place)>,
    found: BTreeMap<String, Place>,
}

impl Walk {
    fn take(&mut self, event: &Event<'_>, span: Range<usize>) {
        match event {
            Event::Scalar { value, .. } => {
                self.widen(span.end);
                self.node(Some(value), span, None);
            }
            Event::Alias { .. } => {
                self.widen(span.end);
                self.node(None, span, None);
            }
            Event::SequenceStart { style, .. } => {
                let is_block = *style == StructureStyle::Block;
                self.node(None, span, Some(is_block));
                self.levels.push(Level::new(false));
            }
            Event::MappingStart { .. } => {
                self.node(None, span, None);
                // What a mapping says is no list of labels, so nobody asks for its place.
                self.levels.push(Level::new(true));
            }
            Event::SequenceEnd { .. } | Event::MappingEnd { .. } => {
                self.levels.pop();
                self.close(span.end);
            }
            _ => {}
        }
    }

    /// A node begins at `span`. `text` is what it says, `list` whether it is a list, and one with an item on each line.
    fn node(&mut self, text: Option<&str>, span: Range<usize>, list: Option<bool>) {
        let job = self.job().map(str::to_owned);
        let Some(level) = self.levels.last_mut().filter(|level| level.is_mapping) else {
            return;
        };
        level.wants_value = !level.wants_value;
        if level.wants_value {
            (level.key, level.key_end) = (text.map(str::to_owned), span.end);
        } else if let Some(job) = job {
            let place = Place {
                key_end: level.key_end,
                value: span,
                is_block: list.unwrap_or(false),
            };
            if list.is_some() {
                self.open = Some((job, place));
            } else {
                self.found.insert(job, place);
            }
        }
    }

    /// The job whose `runs-on:` has the next node for its value.
    fn job(&self) -> Option<&str> {
        let [root, jobs, job] = &self.levels[..] else {
            return None;
        };
        let is_there = root.key.as_deref() == Some(JOBS) && job.key.as_deref() == Some(KEY) && job.wants_value;
        jobs.key.as_deref().filter(|_| is_there)
    }

    /// The open list goes at least up to `end`.
    fn widen(&mut self, end: usize) {
        if let Some((_, place)) = &mut self.open {
            place.value.end = place.value.end.max(end);
        }
    }

    /// A collection ended at `end`.
    fn close(&mut self, end: usize) {
        // The levels of a job are the document, `jobs` and itself.
        if self.levels.len() == 3
            && let Some((job, mut place)) = self.open.take()
        {
            // The end of a list of lines is where the next key begins.
            if !place.is_block {
                place.value.end = end;
            }
            self.found.insert(job, place);
        }
    }
}

impl Level {
    const fn new(is_mapping: bool) -> Self {
        Self {
            is_mapping,
            key: None,
            key_end: 0,
            wants_value: false,
        }
    }
}

impl Place {
    /// What to change in `text` to have `list` there. The comment beside the key stays. Those between the items of a list go
    /// with them. `None` when there is something else between the key and its value, such as an anchor or the
    /// `|` of a text of several lines.
    pub(super) fn put(&self, text: &str, list: &str) -> Option<Vec<Splice>> {
        let between = text.get(self.key_end..self.value.start).unwrap_or_default();
        let gap = between.trim_start().strip_prefix(':')?;
        let is_nothing = |line: &str| {
            // A list that is not indented begins behind its first dash.
            let is_dash = self.is_block && line.trim() == "-";
            line.trim().is_empty() || line.trim_start().starts_with('#') || is_dash
        };
        if !gap.split(BREAKS).all(is_nothing) {
            return None;
        }
        let Some(first_line) = gap.find(BREAKS) else {
            return Some(vec![(self.value.clone(), list.to_owned())]);
        };
        let colon_end = self.value.start - gap.len();
        let old = text.get(self.value.clone()).unwrap_or_default().trim_end();
        let mut end = self.value.start + old.len();
        if self.is_block {
            // A comment beside the last item.
            let rest = text.get(end..).unwrap_or_default();
            end += rest.find(BREAKS).unwrap_or(rest.len());
        }
        Some(vec![
            (colon_end..colon_end, format!(" {list}")),
            (colon_end + first_line..end, String::new()),
        ])
    }
}

/// How a line can end.
const BREAKS: [char; 2] = ['\n', '\r'];

/// `text` with `splices`, none of which overlap.
pub(super) fn apply(text: &str, mut splices: Vec<Splice>) -> Option<String> {
    splices.sort_by_key(|(range, _)| (range.start, range.end));
    let mut edited = String::with_capacity(text.len());
    let mut done = 0;
    for (range, new) in splices {
        edited.push_str(text.get(done..range.start)?);
        edited.push_str(&new);
        done = range.end;
    }
    edited.push_str(text.get(done..)?);
    Some(edited)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `text` with `[x]` for the machine of the job `a`.
    fn put(text: &str) -> Option<String> {
        apply(text, places(text).get("a")?.put(text, "[x]")?)
    }

    fn job(lines: &str) -> String {
        format!("on: push\njobs:\n  a:\n{lines}    steps: []\n")
    }

    #[test]
    fn only_the_value_changes() {
        for (old, new) in [
            ("    runs-on:\n    - [b]\n    - a\n", "    runs-on: [x]\n"),
            ("    runs-on: ubuntu-latest\n", "    runs-on: [x]\n"),
            ("    runs-on:   'a b'   # why\n", "    runs-on:   [x]   # why\n"),
            ("    \"runs-on\": [a, b] # why\r\n", "    \"runs-on\": [x] # why\r\n"),
            ("    runs-on: [a, # one\n      b]\n", "    runs-on: [x]\n"),
            ("    runs-on:\n      - a\n      - b\n", "    runs-on: [x]\n"),
            ("    runs-on:\n    - a\n    - 'é' # last\n\n", "    runs-on: [x]\n\n"),
            (
                "    runs-on: # why\r\n      # one\r\n      - a\r\n    # next\r\n",
                "    runs-on: [x] # why\r\n    # next\r\n",
            ),
            ("    runs-on:\n      a # one\n", "    runs-on: [x] # one\n"),
            ("    runs-on:\n      [a]\n", "    runs-on: [x]\n"),
            (
                "    runs-on:\n      - >\n        a\n    # next\n",
                "    runs-on: [x]\n    # next\n",
            ),
            (
                "    # runs-on: b\n    env: {runs-on: c}\n    runs-on: a\n",
                "    # runs-on: b\n    env: {runs-on: c}\n    runs-on: [x]\n",
            ),
        ] {
            assert_eq!(put(&job(old)).as_deref(), Some(job(new).as_str()), "{old:?}");
        }
    }

    #[test]
    fn a_job_is_found_however_it_is_written() {
        for (old, new) in [
            (
                "jobs: {a: {runs-on: b, steps: []}}",
                "jobs: {a: {runs-on: [x], steps: []}}",
            ),
            (
                "\"jobs\":\n    'a': # me\n          runs-on: b",
                "\"jobs\":\n    'a': # me\n          runs-on: [x]",
            ),
            (
                "[l]: 1\nx: {jobs: {a: {runs-on: b}}}\njobs: {a: {runs-on: c}}",
                "[l]: 1\nx: {jobs: {a: {runs-on: b}}}\njobs: {a: {runs-on: [x]}}",
            ),
            (
                "l: &l [b]\njobs: {a: {runs-on: *l }}",
                "l: &l [b]\njobs: {a: {runs-on: [x] }}",
            ),
            (
                "\u{feff}é: 1\njobs: {a: {runs-on: c}}",
                "\u{feff}é: 1\njobs: {a: {runs-on: [x]}}",
            ),
        ] {
            assert_eq!(put(old).as_deref(), Some(new), "{old:?}");
        }
    }

    #[test]
    fn what_is_not_only_a_value_stays() {
        for text in [
            "jobs: {a: {runs-on: &l [b]}}",
            "jobs: {a: {runs-on: !!str b}}",
            "jobs:\n  a:\n    runs-on: >-\n      b\n",
            "jobs: {a: {runs-on: &l\n  # one\n  b}}",
            "jobs: {b: &j {runs-on: b}, a: *j}",
            "jobs: {a: {steps: []}}",
            "jobs:\n  a:\n    ? runs-on # why\n    : b\n",
            "- jobs",
        ] {
            assert_eq!(put(text), None, "{text}");
        }
        // In the middle of a letter.
        for range in [1..1, 0..1] {
            assert_eq!(apply("é", vec![(range, String::new())]), None);
        }
    }
}
