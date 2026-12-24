//! Finds known secrets in bytes, in time linear in the text however much their copies overlap.

use std::ops::Range;

/// Stands for a secret until the rules have run. Digits match the value of every rule. Its first digit occurs nowhere
/// else in it, so text next to a marker can never make another one.
pub(super) const MARKER: &str = "90142637185023641708253614072531";

/// A secret to look for, prepared for the Knuth-Morris-Pratt search. It has no `Debug`.
#[derive(PartialEq, Eq)]
pub(super) struct Needle {
    bytes: Vec<u8>,
    /// For each prefix, how long its longest proper prefix is that is also its suffix.
    fallback: Vec<usize>,
}

impl Needle {
    pub(super) fn new(secret: &str) -> Self {
        let mut needle = Self {
            bytes: secret.as_bytes().to_vec(),
            fallback: vec![0],
        };
        let mut matched = 0;
        for byte in secret.bytes().skip(1) {
            matched = needle.advance(matched, byte);
            needle.fallback.push(matched);
        }
        needle
    }

    /// How many bytes of the secret match after `byte`, when `matched` did before it.
    fn advance(&self, mut matched: usize, byte: u8) -> usize {
        while self.bytes.get(matched) != Some(&byte) {
            let Some(last) = matched.checked_sub(1) else {
                return 0;
            };
            matched = self.fallback.get(last).copied().unwrap_or(0);
        }
        matched + 1
    }
}

/// Where secrets are in a text.
#[derive(Debug, PartialEq, Eq)]
pub(super) struct Occurrences {
    /// What whole secrets cover, in order. Overlapping ones are one range, so that no piece of either is left.
    pub(super) ranges: Vec<Range<usize>>,
    /// Where the earliest secret starts that the end of the text cuts off; the length of the text when none is.
    pub(super) partial: usize,
}

impl Occurrences {
    /// Up to where the text can be cut off without cutting a secret. The end of a whole secret can also start another one,
    /// so [`partial`](Self::partial) alone can lie inside of it.
    pub(super) fn before_cut(&self) -> usize {
        let around = self.ranges.iter().find(|range| range.contains(&self.partial));
        around.map_or(self.partial, |range| range.start)
    }
}

pub(super) fn occurrences<'n>(needles: impl IntoIterator<Item = &'n Needle>, text: &[u8]) -> Occurrences {
    let mut found = Vec::new();
    let mut partial = text.len();
    for needle in needles {
        let length = needle.bytes.len();
        let mut matched = 0;
        for (index, byte) in text.iter().enumerate() {
            matched = needle.advance(matched, *byte);
            if matched == length {
                found.push(index + 1 - length..index + 1);
            }
        }
        // A whole secret at the very end can also be the start of the next copy.
        let begun = if matched == length {
            needle.fallback.last().copied().unwrap_or(0)
        } else {
            matched
        };
        partial = partial.min(text.len() - begun);
    }
    Occurrences {
        ranges: merged(found),
        partial,
    }
}

fn merged(mut ranges: Vec<Range<usize>>) -> Vec<Range<usize>> {
    ranges.sort_by_key(|range| range.start);
    let mut merged: Vec<Range<usize>> = Vec::new();
    for range in ranges {
        match merged.last_mut() {
            Some(last) if range.start < last.end => last.end = last.end.max(range.end),
            _ => merged.push(range),
        }
    }
    merged
}

/// `text` with each of `ranges`, which are in order and apart, replaced by the marker.
pub(super) fn replace_with_marker(ranges: &[Range<usize>], text: &[u8]) -> Vec<u8> {
    let starts = std::iter::once(0).chain(ranges.iter().map(|range| range.end));
    let ends = ranges.iter().map(|range| range.start).chain([text.len()]);
    let kept: Vec<&[u8]> = starts
        .zip(ends)
        .map(|(start, end)| text.get(start..end).unwrap_or_default())
        .collect();
    kept.join(MARKER.as_bytes())
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;

    #[test]
    fn a_marker_cannot_arise_next_to_another() {
        let first = MARKER.chars().next().unwrap();
        assert_eq!(MARKER.matches(first).count(), 1);
    }

    proptest! {
        /// Against a search that compares every position.
        #[test]
        fn it_finds_what_a_simple_search_finds(
            secrets in proptest::collection::vec("[ab]{1,6}", 0..4),
            text in "[abc]{0,40}",
        ) {
            let needles: Vec<Needle> = secrets.iter().map(|secret| Needle::new(secret)).collect();
            let found = occurrences(&needles, text.as_bytes());

            let is_covered = |position: usize| {
                secrets.iter().any(|secret| {
                    (0..text.len()).any(|start| {
                        text[start..].starts_with(secret.as_str()) && (start..start + secret.len()).contains(&position)
                    })
                })
            };
            for position in 0..text.len() {
                let is_found = found.ranges.iter().any(|range| range.contains(&position));
                prop_assert_eq!(is_found, is_covered(position), "{} in {}", position, text);
            }
            prop_assert!(found.ranges.windows(2).all(|pair| pair[0].end <= pair[1].start));

            let is_cut = |start: usize| {
                secrets.iter().any(|secret| secret.len() > text.len() - start && secret.starts_with(&text[start..]))
            };
            let partial = (0..text.len()).find(|start| is_cut(*start)).unwrap_or(text.len());
            prop_assert_eq!(found.partial, partial);
        }
    }

    #[test]
    fn each_range_becomes_one_marker() {
        let marked = |ranges: &[Range<usize>]| String::from_utf8(replace_with_marker(ranges, b"abcdef")).unwrap();
        assert_eq!(marked(&[]), "abcdef");
        assert_eq!(marked(&[0..1, 1..2, 5..6]), format!("{MARKER}{MARKER}cde{MARKER}"));
    }
}
