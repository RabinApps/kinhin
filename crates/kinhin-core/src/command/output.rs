//! Reading what a command writes.

use tokio::io::{AsyncRead, AsyncReadExt};
use tokio::process::{Child, ChildStderr, ChildStdout};

use super::{Command, OnText};

/// How much is read at once, in bytes.
const CHUNK: usize = 64 * 1024;

/// Both outputs of a command.
pub(super) struct Output<'a> {
    stdout: Capture<ChildStdout>,
    stderr: Capture<ChildStderr>,
    on_text: &'a mut OnText<'a>,
    /// How many more bytes may come.
    left: Option<usize>,
    is_over_limit: bool,
}

impl<'a> Output<'a> {
    pub(super) fn new(child: &mut Child, command: &Command, on_text: &'a mut OnText<'a>) -> Self {
        Self {
            stdout: Capture::new(child.stdout.take(), command.retained_output, true),
            stderr: Capture::new(child.stderr.take(), command.retained_output, command.streams_errors),
            on_text,
            left: command.output_limit,
            is_over_limit: false,
        }
    }

    pub(super) const fn has_ended(&self) -> bool {
        self.stdout.pipe.is_none() && self.stderr.pipe.is_none()
    }

    pub(super) const fn is_over_limit(&self) -> bool {
        self.is_over_limit
    }

    /// Takes the next chunk of either output; waits for ever once both have ended. Nothing is lost when this is dropped before it returns.
    pub(super) async fn read(&mut self) {
        let (count, is_stdout) = tokio::select! {
            count = self.stdout.read() => (count, true),
            count = self.stderr.read() => (count, false),
        };
        if let Some(left) = &mut self.left {
            self.is_over_limit |= count > *left;
            *left = left.saturating_sub(count);
        }
        // Past the limit it is only read so that the command does not wait for us while it is stopped.
        if self.is_over_limit {
            return;
        }
        let text = if is_stdout {
            self.stdout.keep(count)
        } else {
            self.stderr.keep(count)
        };
        if !text.is_empty() {
            (self.on_text)(&text);
        }
    }

    /// Reads until both outputs end.
    pub(super) async fn finish(&mut self) {
        while !self.has_ended() {
            self.read().await;
        }
    }

    /// What was written to standard output and standard error.
    pub(super) fn into_text(self) -> (String, String) {
        (self.stdout.into_text(), self.stderr.into_text())
    }
}

/// One output, and what is kept of it.
struct Capture<R> {
    /// `None` once it has ended.
    pipe: Option<R>,
    buffer: Vec<u8>,
    kept: Vec<u8>,
    /// How much of the end is kept; all of it when `None`.
    limit: Option<usize>,
    /// Decodes what is handed on; `None` when nothing is.
    decoder: Option<Utf8Chunks>,
}

impl<R: AsyncRead + Unpin> Capture<R> {
    fn new(pipe: Option<R>, limit: Option<usize>, is_handed_on: bool) -> Self {
        Self {
            pipe,
            buffer: vec![0; CHUNK],
            kept: Vec::new(),
            limit,
            decoder: is_handed_on.then(Utf8Chunks::default),
        }
    }

    /// Reads the next chunk into the buffer and returns its length, 0 at the end; after that it never returns. An output
    /// that cannot be read has ended.
    async fn read(&mut self) -> usize {
        let Some(pipe) = &mut self.pipe else {
            return std::future::pending().await;
        };
        let count = pipe.read(&mut self.buffer).await.unwrap_or(0);
        if count == 0 {
            self.pipe = None;
        }
        count
    }

    /// Keeps the chunk of `count` bytes that was just read, and returns the text to hand on.
    fn keep(&mut self, count: usize) -> String {
        let chunk = self.buffer.get(..count).unwrap_or_default();
        self.kept.extend_from_slice(chunk);
        let text = self.decoder.as_mut().map(|decoder| {
            if count == 0 {
                decoder.finish()
            } else {
                decoder.decode(chunk)
            }
        });
        // Not at every chunk, because it moves all that is kept.
        if self.limit.is_some_and(|limit| self.kept.len() / 2 > limit) {
            self.cut();
        }
        text.unwrap_or_default()
    }

    fn cut(&mut self) {
        let surplus = self.limit.map_or(0, |limit| self.kept.len().saturating_sub(limit));
        self.kept.drain(..surplus);
    }

    fn into_text(mut self) -> String {
        self.cut();
        String::from_utf8_lossy(&self.kept).into_owned()
    }
}

/// Decodes UTF-8 that arrives in chunks: a character that a chunk cuts off waits for the next.
#[derive(Default)]
struct Utf8Chunks {
    held: Vec<u8>,
}

impl Utf8Chunks {
    /// The text up to the last character that is complete.
    fn decode(&mut self, chunk: &[u8]) -> String {
        self.held.extend_from_slice(chunk);
        let complete = self.held.len() - incomplete_end(&self.held);
        let bytes: Vec<u8> = self.held.drain(..complete).collect();
        String::from_utf8_lossy(&bytes).into_owned()
    }

    /// The rest. A character that never became complete is U+FFFD.
    fn finish(&mut self) -> String {
        String::from_utf8_lossy(&std::mem::take(&mut self.held)).into_owned()
    }
}

/// How many bytes at the end of `bytes` begin a character that needs more.
fn incomplete_end(bytes: &[u8]) -> usize {
    // A character has at most 4 bytes, so an incomplete one at most 3.
    let end = (1_u32..=3).zip(bytes.iter().rev());
    let mut lead = end.skip_while(|(_, byte)| byte.leading_ones() == 1);
    let incomplete = lead.next().filter(|(length, byte)| byte.leading_ones() > *length);
    incomplete.map_or(0, |(length, _)| usize::try_from(length).unwrap_or(0))
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;

    // ShellStreamTests.testAMultiByteCharacterSplitAcrossReadsIsNotCorrupted
    #[test]
    fn a_split_character_waits_for_its_end() {
        let mut decoder = Utf8Chunks::default();
        let bytes = "a✓b".as_bytes();
        assert_eq!(decoder.decode(&bytes[..2]), "a");
        assert_eq!(decoder.decode(&bytes[2..3]), "");
        assert_eq!(decoder.decode(&bytes[3..]), "✓b");
        assert_eq!(decoder.decode(&bytes[1..3]), "");
        assert_eq!(decoder.finish(), "\u{fffd}");
        assert_eq!(decoder.finish(), "");
    }

    proptest! {
        /// Of any bytes, valid or not: from pieces of characters of each length.
        #[test]
        fn the_pieces_add_up_to_the_whole(
            chunks in proptest::collection::vec(
                proptest::collection::vec(prop::sample::select(b"a\xe2\x9c\x93\xf0\x9f\x98\x80\xc3\xa9\xff".to_vec()), 0..6),
                0..8,
            ),
        ) {
            let mut decoder = Utf8Chunks::default();
            let pieces: String = chunks.iter().map(|chunk| decoder.decode(chunk)).collect();
            let whole = String::from_utf8_lossy(&chunks.concat()).into_owned();
            prop_assert_eq!(pieces + &decoder.finish(), whole);
        }
    }
}
