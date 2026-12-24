//! "Did you mean …?" for keys and for values from a fixed list.

use std::iter::{once, repeat};

/// The candidate closest to `input`, when it is close enough to be what was meant. Case, `-` and `_` do not count, so
/// `max-runners` and `maxRunners` both find `max_runners`. The first of equals wins.
pub(crate) fn closest<'a>(input: &str, candidates: impl IntoIterator<Item = &'a str>) -> Option<&'a str> {
    let target = normalized(input);
    // A typo is a couple of keystrokes: more for a longer name, but never more than a third of it.
    let allowed = (target.len() / 3).clamp(1, 3);
    let distances = candidates
        .into_iter()
        .map(|candidate| (distance(&target, &normalized(candidate)), candidate));
    let (distance, best) = distances.min_by_key(|(distance, _)| *distance)?;
    (!target.is_empty() && distance <= allowed).then_some(best)
}

/// ` — did you mean 'x'?`, or nothing when no candidate is close.
pub(crate) fn hint<'a>(input: &str, candidates: impl IntoIterator<Item = &'a str>) -> String {
    closest(input, candidates).map_or_else(String::new, |near| format!(" — did you mean '{near}'?"))
}

fn normalized(text: &str) -> Vec<char> {
    let text = text.to_lowercase();
    text.chars()
        .filter(|character| !matches!(character, '_' | '-'))
        .collect()
}

/// The number of insertions, deletions, substitutions and swaps of two neighbours between two texts.
fn distance(from: &[char], to: &[char]) -> usize {
    // One row per character of `from`, each with the distance to every start of `to`.
    let mut two_ago: Vec<usize> = Vec::new();
    let mut previous: Vec<usize> = (0..=to.len()).collect();
    let mut left_from = None;
    for (row, from) in from.iter().enumerate() {
        let mut current = vec![row + 1];
        let mut left = row + 1;
        let mut left_to = None;
        // Swapped neighbours cost one more than two rows up and two columns left, where there are such.
        let swaps = once(None).chain(two_ago.iter().map(Some)).chain(repeat(None));
        let ends = previous.iter().zip(previous.iter().skip(1));
        for ((to, (diagonal, up)), swap) in to.iter().zip(ends).zip(swaps) {
            left = (up + 1).min(left + 1).min(diagonal + usize::from(from != to));
            if let Some(swap) = swap
                && left_from == Some(to)
                && left_to == Some(from)
            {
                left = left.min(swap + 1);
            }
            left_to = Some(to);
            current.push(left);
        }
        left_from = Some(from);
        two_ago = std::mem::replace(&mut previous, current);
    }
    previous.last().copied().unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    // ConfigUnknownKeysTests.testEditDistance
    #[test]
    fn a_swap_is_one_edit() {
        for (from, to, expected) in [
            ("kitten", "sitting", 3),
            ("", "abc", 3),
            ("abc", "", 3),
            ("abc", "abc", 0),
            ("scpoe", "scope", 1),
            ("ab", "ba", 1),
            ("abcd", "badc", 2),
            ("ca", "abc", 3),
        ] {
            let edits = distance(&normalized(from), &normalized(to));
            assert_eq!(edits, expected, "{from} {to}");
        }
    }

    // ConfigUnknownKeysTests.testClosestIgnoresCaseAndSeparatorsAndRejectsFarMatches
    #[test]
    fn only_a_close_candidate_is_suggested() {
        let keys = ["max_runners", "min_runners", "poll_interval"];
        assert_eq!(closest("MaxRunners", keys), Some("max_runners"));
        assert_eq!(closest("poll_intervall", keys), Some("poll_interval"));
        assert_eq!(closest("frobnicate", keys), None);
        assert_eq!(closest("", keys), None);
        assert_eq!(closest("-", ["a"]), None);
        assert_eq!(closest("xyz", ["cpu"]), None);
        assert_eq!(
            closest("mx_runners", ["max_runners", "min_runners"]),
            Some("max_runners")
        );
        assert_eq!(closest("a", []), None);
        assert_eq!(hint("tarts", ["docker", "tart"]), " — did you mean 'tart'?");
        assert_eq!(hint("x", ["docker"]), "");
    }
}
