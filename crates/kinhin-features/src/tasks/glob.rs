//! Patterns for the paths of artifacts, as `fnmatch` reads them without flags: `*` also matches a `/`.

/// Whether `path` matches `pattern`: `*`, `?`, `[a-z]`, `[!a-z]`, and `\` in front of a character that means itself.
pub(super) fn matches(pattern: &str, path: &str) -> bool {
    let pattern: Vec<char> = pattern.chars().collect();
    let path: Vec<char> = path.chars().collect();
    // The pattern and the path behind the last star. A star that took too little is tried again with one more, and only
    // the last one has to be: so the work is bounded by the two lengths multiplied.
    let mut star: Option<(&[char], &[char])> = None;
    let (mut left, mut rest) = (pattern.as_slice(), path.as_slice());
    loop {
        if let Some(behind) = left.strip_prefix(&['*']) {
            star = Some((behind, rest));
            left = behind;
            continue;
        }
        if left.is_empty() && rest.is_empty() {
            return true;
        }
        let one = rest
            .split_first()
            .and_then(|(&c, after)| Some((after_one(left, c)?, after)));
        if let Some((pattern, after)) = one {
            (left, rest) = (pattern, after);
            continue;
        }
        let Some((behind, [_, after @ ..])) = star else {
            return false;
        };
        star = Some((behind, after));
        (left, rest) = (behind, after);
    }
}

/// What follows in `pattern` when its first part, which is no star, matches `c`.
fn after_one(pattern: &[char], c: char) -> Option<&[char]> {
    match pattern {
        ['?', rest @ ..] => Some(rest),
        ['[', rest @ ..] => match after_class(rest, c) {
            Some((is_in, rest)) => is_in.then_some(rest),
            // Without an end it is an ordinary character.
            None => (c == '[').then_some(rest),
        },
        ['\\', escaped, rest @ ..] => (*escaped == c).then_some(rest),
        [first, rest @ ..] => (*first == c).then_some(rest),
        [] => None,
    }
}

/// Whether `c` is in the class whose inside `pattern` starts with, and what follows it. `None` when it has no end.
fn after_class(pattern: &[char], c: char) -> Option<(bool, &[char])> {
    let (is_negated, mut rest) = match pattern {
        ['!' | '^', rest @ ..] => (true, rest),
        _ => (false, pattern),
    };
    let mut is_in = false;
    let mut is_first = true;
    loop {
        match rest {
            // As the first character it is one of the class.
            [']', after @ ..] if !is_first => return Some((is_in != is_negated, after)),
            [low, '-', high, after @ ..] if *high != ']' => {
                is_in |= (*low..=*high).contains(&c);
                rest = after;
            }
            [one, after @ ..] => {
                is_in |= *one == c;
                rest = after;
            }
            [] => return None,
        }
        is_first = false;
    }
}

#[cfg(test)]
mod tests {
    use super::matches;

    #[test]
    fn a_pattern_matches_as_in_a_shell() {
        for (pattern, matching, others) in [
            (
                "report.txt",
                vec!["report.txt"],
                vec!["report.txt2", "a/report.txt", "", "report"],
            ),
            (
                "*.txt",
                vec![".txt", "a.txt", "out/deep/a.txt", "a.txt.txt"],
                vec!["a.txt.log", "txt"],
            ),
            ("out/*", vec!["out/", "out/a", "out/a/b"], vec!["out", "in/a"]),
            ("*a*b*", vec!["ab", "xaxbx", "aabb"], vec!["ba", "a"]),
            ("**", vec!["", "a"], vec![]),
            ("a?c", vec!["abc", "a/c", "aéc"], vec!["ac", "abbc"]),
            ("[a-c]1", vec!["a1", "c1"], vec!["d1", "1"]),
            ("[!a-c]", vec!["d", "-"], vec!["a"]),
            ("[^ab]", vec!["c"], vec!["b"]),
            ("[]x]", vec!["]", "x"], vec!["y"]),
            ("[a-]", vec!["a", "-"], vec!["b"]),
            ("[ab", vec!["[ab"], vec!["a"]),
            (r"\*", vec!["*"], vec!["a", r"\*"]),
            (r"a\", vec![r"a\"], vec!["a"]),
        ] {
            assert!(matching.iter().all(|path| matches(pattern, path)), "{pattern}");
            assert!(!others.iter().any(|path| matches(pattern, path)), "{pattern}");
        }
    }

    #[test]
    fn many_stars_take_no_long_time() {
        let pattern = "a*".repeat(50) + "b";
        assert!(!matches(&pattern, &"a".repeat(4_000)));
    }
}
