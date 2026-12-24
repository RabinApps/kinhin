//! Making a job's output readable. Ported from `PipelineLogText.swift`, without the section marks of GitLab, which is
//! not ported yet.

use kinhin_core::terminal::{Keep, TerminalSanitizer};
use kinhin_domain::{PipelineStep, Timestamp};

/// The most characters shown.
const SHOWN: usize = 200_000;
/// The most bytes that are looked at. More could not be shown.
const READ: usize = 1_048_576;

/// The end of `raw` without escape sequences, and with only the last state of a line that was written over, as a
/// progress bar does. Also returns whether the start was cut.
#[must_use]
pub fn clean_log(raw: &str) -> (String, bool) {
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

/// The lines of a job's log that are from `step`, one of `steps`: those from its start to the start of the next one
/// that ran. GitHub gives whole seconds for a step, so a line in the second between two is of the later one. A line
/// without a time belongs to the one above it.
pub(crate) fn lines_of_step(log: &str, steps: &[PipelineStep], step: &PipelineStep) -> String {
    let second = |step: &PipelineStep| Some(step.started_at?.timestamp().unix_seconds().floor());
    let mut from_here = steps.iter().skip_while(|other| *other != step);
    let Some(start) = from_here.next().and_then(second) else {
        return String::new();
    };
    let end = from_here.find_map(second).unwrap_or(f64::INFINITY);
    let mut is_inside = false;
    // The log starts with a byte order mark.
    let lines = log.trim_start_matches('\u{feff}').split('\n');
    let lines = lines.filter(|line| {
        if let Some(time) = line.split(' ').next().and_then(Timestamp::parse_iso8601) {
            let time = time.unix_seconds();
            is_inside = start <= time && time < end;
        }
        is_inside
    });
    lines.collect::<Vec<_>>().join("\n")
}

#[cfg(test)]
mod tests {
    use kinhin_domain::PipelineStepState;

    use super::*;

    // PipelineLogTextTests, the slices
    #[test]
    fn a_step_has_the_lines_up_to_the_start_of_the_next() {
        let step = |name: &str, second: Option<&str>| PipelineStep {
            started_at: second
                .and_then(|second| Timestamp::parse_iso8601(&format!("2026-10-02T10:00:{second}Z")))
                .map(Into::into),
            ..PipelineStep::new(name, PipelineStepState::Succeeded)
        };
        let steps = [
            step("set up", Some("01")),
            step("skipped", None),
            step("build", Some("03")),
            step("test", Some("05.9")),
        ];
        let log = "\u{feff}2026-10-02T10:00:01.1234567Z a\n2026-10-02T10:00:02Z b\nmore\n\
                   2026-10-02T10:00:03.0000001Z c\n2026-10-02T10:00:05.1Z d\n";
        for (step, expected) in [
            (
                &steps[0],
                "2026-10-02T10:00:01.1234567Z a\n2026-10-02T10:00:02Z b\nmore",
            ),
            (&steps[1], ""),
            (&steps[2], "2026-10-02T10:00:03.0000001Z c"),
            (&steps[3], "2026-10-02T10:00:05.1Z d\n"),
            (&step("unknown", Some("01")), ""),
        ] {
            assert_eq!(lines_of_step(log, &steps, step), expected, "{}", step.name);
        }
    }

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
            assert_eq!(clean_log(raw), (expected.to_owned(), false), "{raw:?}");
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
