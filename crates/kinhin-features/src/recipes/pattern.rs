//! Regular expressions that are part of the program.

use std::sync::LazyLock;

use regex::{Captures, Regex};

/// One that is compiled when it is first used. A test compiles them all, so none is ever `None`.
pub(super) type Pattern = LazyLock<Option<Regex>>;

/// A [`Pattern`] of this text.
macro_rules! pattern {
    ($text:expr) => {
        std::sync::LazyLock::new(|| regex::Regex::new($text).ok())
    };
}
pub(super) use pattern;

/// Every place in `text` that `pattern` matches.
pub(super) fn matches<'a>(pattern: &'a Pattern, text: &'a str) -> impl Iterator<Item = Captures<'a>> {
    pattern.iter().flat_map(|pattern| pattern.captures_iter(text))
}

/// Whether `pattern` matches somewhere in `text`.
pub(super) fn is_match(pattern: &Pattern, text: &str) -> bool {
    pattern.as_ref().is_some_and(|pattern| pattern.is_match(text))
}

/// What the group with this `number` holds, or nothing.
pub(super) fn group<'a>(found: &Captures<'a>, number: usize) -> &'a str {
    found.get(number).map_or("", |group| group.as_str())
}

/// The text behind the match.
pub(super) fn after<'a>(found: &Captures<'_>, text: &'a str) -> &'a str {
    let end = found.get(0).map_or(0, |found| found.end());
    text.split_at(end).1
}
