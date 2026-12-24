//! The start and the end of what a task prints. `TaskLogBuffer.swift`.

/// How many bytes of each are kept.
pub(super) const KEPT: usize = 256 * 1024;

/// The log of a run, with a limit: a task that prints without end cannot fill the disk, and the first and the last error
/// are both still there.
///
/// It takes masked text only. A cut through a secret would leave pieces that nothing recognises.
#[derive(Debug)]
pub(super) struct LogBuffer {
    /// The limit for the start, and again for the end.
    kept: usize,
    head: String,
    /// The start is full: what follows belongs to the end, also when it would still fit.
    is_head_full: bool,
    tail: String,
    /// How many bytes between the two are gone.
    dropped: usize,
}

impl LogBuffer {
    pub(super) const fn new(kept: usize) -> Self {
        Self {
            kept,
            head: String::new(),
            is_head_full: false,
            tail: String::new(),
            dropped: 0,
        }
    }

    pub(super) fn append(&mut self, text: &str) {
        let room = if self.is_head_full {
            0
        } else {
            self.kept.saturating_sub(self.head.len())
        };
        let (start, rest) = text.split_at(text.floor_char_boundary(room));
        self.head.push_str(start);
        self.is_head_full |= !rest.is_empty();
        self.tail.push_str(rest);
        // Not with every piece: each cut moves the rest of the text.
        if self.tail.len() > self.kept.saturating_mul(2) {
            let cut = self.surplus();
            self.tail.drain(..cut);
            self.dropped += cut;
        }
    }

    /// The log as it reads now.
    pub(super) fn text(&self) -> String {
        let cut = self.surplus();
        let (_, end) = self.tail.split_at(cut);
        match self.dropped + cut {
            0 => format!("{}{end}", self.head),
            dropped => format!("{}\n… {dropped} bytes of output omitted …\n{end}", self.head),
        }
    }

    /// How many bytes at the start of the tail are over its limit, up to the end of a character.
    fn surplus(&self) -> usize {
        self.tail.ceil_char_boundary(self.tail.len().saturating_sub(self.kept))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn log(kept: usize, pieces: &[&str]) -> String {
        let mut buffer = LogBuffer::new(kept);
        for piece in pieces {
            buffer.append(piece);
        }
        buffer.text()
    }

    #[test]
    fn a_short_log_is_kept_whole() {
        assert_eq!(log(4, &[]), "");
        assert_eq!(log(4, &["ab", "cd", "efgh"]), "abcdefgh");
    }

    #[test]
    fn the_middle_of_a_long_one_is_left_out() {
        let text = "abcd\n… 1 bytes of output omitted …\nfghi";
        assert_eq!(log(4, &["abcdefghi"]), text);
        let text = "abcd\n… 9 bytes of output omitted …\nnopq";
        assert_eq!(log(4, &["abcdefghijklm", "nopq"]), text);
    }

    #[test]
    fn no_character_is_cut() {
        // The second one does not fit, so the start ends in front of it for good.
        assert_eq!(log(3, &["éé", "x"]), "ééx");
        assert_eq!(log(3, &["éé", "xéé"]), "é\n… 5 bytes of output omitted …\né");
    }

    #[test]
    fn output_without_end_stays_small() {
        let mut buffer = LogBuffer::new(10);
        for _ in 0..1_000 {
            buffer.append("0123456789");
        }
        assert!(buffer.tail.len() <= 20);
        let text = "0123456789\n… 9980 bytes of output omitted …\n0123456789";
        assert_eq!(buffer.text(), text);
    }
}
