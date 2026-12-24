//! Making raw output readable. `PipelineLogText.clean`, without the section marks of GitLab, whose output is never read
//! from an instance.

use kinhin_core::terminal::{Keep, TerminalSanitizer};

/// The most characters shown.
const SHOWN: usize = 200_000;
/// The most bytes that are looked at. More could not be shown.
const READ: usize = 1_048_576;

/// The end of `raw` without escape sequences, and with only the last state of a line that was written over, as a progress
/// bar does. Also returns whether the start was cut.
pub(crate) fn clean(raw: &str) -> (String, bool) {
    limited(raw, READ, SHOWN)
}

fn limited(raw: &str, read: usize, shown: usize) -> (String, bool) {
    let start = raw.ceil_char_boundary(raw.len().saturating_sub(read));
    let tail = if start == 0 {
        raw
    } else {
        whole_lines(raw.split_at(start).1)
    };
    let text = TerminalSanitizer::new(Keep {
        colors: false,
        carriage_returns: true,
    })
    .append(tail);
    let last_state = |line: &str| {
        let states = line.strip_suffix('\r').unwrap_or(line).rsplit('\r');
        states
            .into_iter()
            .find(|state| !state.is_empty())
            .unwrap_or("")
            .to_owned()
    };
    let text = text.split('\n').map(last_state).collect::<Vec<_>>().join("\n");
    let first = text
        .char_indices()
        .rev()
        .take(shown)
        .last()
        .map_or(0, |(index, _)| index);
    if first == 0 {
        return (text, start > 0);
    }
    (whole_lines(text.split_at(first).1).to_owned(), true)
}

/// `cut` without its first line, which lacks its start. A single line stays.
fn whole_lines(cut: &str) -> &str {
    cut.split_once('\n').map_or(cut, |(_, rest)| rest)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `PipelineLogTextTests`
    #[test]
    fn output_is_cleaned_for_display() {
        for (raw, expected) in [
            ("\u{1b}[32mok\u{1b}[0m done\n", "ok done\n"),
            ("one\r\ntwo\r\n", "one\ntwo\n"),
            ("10%\r50%\r100%\nnext", "100%\nnext"),
            ("cleared\r\r\n\r\nlast", "cleared\n\nlast"),
            ("", ""),
        ] {
            assert_eq!(clean(raw), (expected.to_owned(), false), "{raw:?}");
        }
    }

    /// `PipelineLogTextTests`: only the end is kept, from the start of a line on.
    #[test]
    fn a_long_output_keeps_its_end() {
        for (raw, read, shown, expected, is_cut) in [
            ("first\nsecond\nthird\n", 100, 20, "first\nsecond\nthird\n", false),
            ("first\nsecond\nthird\n", 100, 10, "third\n", true),
            ("first\nsecond\nthird\n", 10, 100, "third\n", true),
            ("abcdef", 100, 3, "def", true),
            ("abcdef", 3, 100, "def", true),
            // Not within a character.
            ("aé✓é", 4, 100, "é", true),
            ("é✓é", 100, 2, "✓é", true),
        ] {
            assert_eq!(
                limited(raw, read, shown),
                (expected.to_owned(), is_cut),
                "{raw:?} {read} {shown}"
            );
        }
    }
}
