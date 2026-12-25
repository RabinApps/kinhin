//! The messages of a client, one on each line. `MCPLineReader`.

use std::io::{BufRead, Read};

/// The most bytes of a message.
pub(super) const LIMIT: u64 = 4 * 1024 * 1024;

/// What a client sent.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Line {
    Message(String),
    /// It was longer than the limit, and is gone.
    TooLarge,
}

/// Gives each line of `input` to `take` as soon as it is there, until the input ends or breaks, or `take` returns false. Never
/// holds more than `limit` bytes of one.
pub(super) fn read(input: &mut dyn BufRead, limit: u64, mut take: impl FnMut(Line) -> bool) {
    loop {
        let mut line = Vec::new();
        // One more, for the line break or to know that it is too long.
        let read = (&mut *input).take(limit.saturating_add(1)).read_until(b'\n', &mut line);
        if !read.is_ok_and(|read| read > 0) {
            return;
        }
        let is_whole = line.ends_with(b"\n") || u64::try_from(line.len()).is_ok_and(|length| length <= limit);
        // The client hears of it now, not when the line ends, if it ever does.
        let goes_on = take(if is_whole {
            Line::Message(String::from_utf8_lossy(&line).into_owned())
        } else {
            Line::TooLarge
        });
        if !goes_on || !is_whole && input.skip_until(b'\n').is_err() {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use std::io::{self, BufReader, Cursor};

    use super::*;

    fn lines(input: &mut dyn BufRead, most: usize) -> Vec<Line> {
        let mut found = Vec::new();
        read(input, 10, |line| {
            found.push(line);
            found.len() < most
        });
        found
    }

    fn message(text: &str) -> Line {
        Line::Message(text.to_owned())
    }

    /// `testLineReaderDropsAnOverlongLineAndKeepsTheNext`
    #[test]
    fn a_line_that_is_too_long_is_dropped_and_the_next_is_not() {
        let text = format!("ok\n{}\n0123456789\nnext\ntail", "x".repeat(200));
        let all = [
            message("ok\n"),
            Line::TooLarge,
            message("0123456789\n"),
            message("next\n"),
            message("tail"),
        ];
        // Also when it comes in small pieces.
        for capacity in [1, 7, 1_000] {
            let mut input = BufReader::with_capacity(capacity, Cursor::new(text.clone()));
            assert_eq!(lines(&mut input, 9), all);
        }
        assert_eq!(lines(&mut Cursor::new(text), 1), [message("ok\n")]);
        assert_eq!(lines(&mut Cursor::new("x".repeat(11)), 9), [Line::TooLarge]);
        assert_eq!(lines(&mut Cursor::new([0xff, b'\n']), 9), [message("\u{fffd}\n")]);
    }

    /// Breaks after what it has.
    struct Broken(Cursor<Vec<u8>>);

    impl Read for Broken {
        fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
            match self.0.read(buffer) {
                Ok(0) => Err(io::ErrorKind::BrokenPipe.into()),
                read => read,
            }
        }
    }

    #[test]
    fn an_input_that_breaks_has_ended() {
        for (text, expected) in [("ok\n".to_owned(), message("ok\n")), ("x".repeat(20), Line::TooLarge)] {
            let mut input = BufReader::new(Broken(Cursor::new(text.into_bytes())));
            assert_eq!(lines(&mut input, 9), [expected]);
        }
    }
}
