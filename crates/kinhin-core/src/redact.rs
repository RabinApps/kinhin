//! Masks credentials before text reaches a log, an error message or the RPC. Ported from `LogRedactor.swift`.
//!
//! Errors and script fragments can hold tokens: forge response bodies, registration commands. Two things find them. The
//! known secrets, registered when they are loaded or minted, are matched literally in every form a server echoes them
//! in, because some have no prefix to recognise. The rules match the formats of common credentials.
//!
//! One [`LogRedactor`] is shared by the whole process, in an `Arc`. Its only lock is held to copy the list of secrets in
//! or out, never while text is searched.

mod chunked;
mod forms;
mod matcher;
mod registry;
mod rules;

pub use chunked::ChunkedOutput;

use std::sync::Arc;

use kinhin_domain::Redactor;
use unicode_segmentation::UnicodeSegmentation;

use matcher::{MARKER, Occurrences, occurrences, replace_with_marker};
use registry::Registry;
use rules::Rules;

/// What stands for a credential in masked text.
pub const MASK: &str = "[REDACTED]";
/// How many bytes of a text an excerpt reads; far more than any message shows.
const EXCERPT_WINDOW: usize = 16 * 1024;

/// Masks credentials in text.
pub struct LogRedactor {
    rules: Rules,
    registry: Registry,
}

impl LogRedactor {
    /// A redactor that knows no secret yet.
    ///
    /// # Errors
    /// When a rule is not a valid pattern. The rules are constants, so this is a bug that every start shows.
    pub fn new() -> Result<Self, regex::Error> {
        Rules::compile().map(|rules| Self {
            rules,
            registry: Registry::default(),
        })
    }

    /// Masks `secret` from now on, and the other forms a server echoes it in. Surrounding white space is not part of it.
    /// One of fewer than 8 characters is ignored: masking it would mangle ordinary text.
    pub fn register_secret(&self, secret: &str) {
        self.registry.add_known(secret);
    }

    /// As [`LogRedactor::register_secret`], for what is minted for one runner: registration tokens and JIT configs. Only
    /// the newest 256 are kept, so a fleet that runs for long does not search for ever more of them; an older one has
    /// expired or was used. Only the value itself is masked, because forges mint them URL-safe.
    pub fn register_registration_secret(&self, secret: &str) {
        self.registry.add_registration(secret);
    }

    /// Whether `text` holds a known secret in any of its forms.
    #[must_use]
    pub fn finds_known(&self, text: &str) -> bool {
        !self.occurrences(text.as_bytes()).ranges.is_empty()
    }

    /// The start of a server's answer for an error message, at most `limit` bytes. Masked before it is cut: a cut through
    /// a secret leaves a piece that nothing recognises.
    #[must_use]
    pub fn excerpt(&self, body: &[u8], limit: usize) -> String {
        let mut masked = self.masked_start(body);
        masked.truncate(masked.floor_char_boundary(limit));
        masked
    }

    /// The first `limit` characters, as a person counts them, of a tool's output. Masked before it is cut.
    #[must_use]
    pub fn head(&self, text: &str, limit: usize) -> String {
        let masked = self.masked_start(text.as_bytes());
        masked.graphemes(true).take(limit).collect()
    }

    /// The last `limit` characters of a tool's output. Masked before it is cut.
    #[must_use]
    pub fn tail(&self, text: &str, limit: usize) -> String {
        let masked = self.masked_end(text);
        let start = masked.graphemes(true).count().saturating_sub(limit);
        masked.graphemes(true).skip(start).collect()
    }

    /// How many bytes of `text`, which goes on, can be masked and shown now: all of it in front of a known secret whose end
    /// has not arrived.
    #[must_use]
    pub fn showable(&self, text: &str) -> usize {
        text.floor_char_boundary(self.occurrences(text.as_bytes()).before_cut())
    }

    /// The masked start of `bytes`, about as much as the window holds.
    fn masked_start(&self, bytes: &[u8]) -> String {
        let Some(window) = bytes.get(..EXCERPT_WINDOW) else {
            return self.redact(&String::from_utf8_lossy(bytes));
        };
        // Masking makes the text shorter, so the end of the window can show: leave out a secret it cuts.
        let whole = self.occurrences(window).before_cut();
        self.redact(&String::from_utf8_lossy(window.split_at(whole).0))
    }

    /// The masked end of `text`, about as much as the window holds, from the start of a line: the window can start in the
    /// middle of a secret. All of `text` when the window has no line that starts in it, because nothing then says where a
    /// secret starts.
    pub(crate) fn masked_end(&self, text: &str) -> String {
        // The byte in front of the window counts, so that a line which starts with the window is whole.
        let before = text.len().saturating_sub(EXCERPT_WINDOW + 1);
        let end = text.split_at(text.ceil_char_boundary(before)).1;
        let lines = end.split_once('\n').map(|(_, lines)| lines);
        let lines = lines.filter(|lines| before > 0 && !lines.is_empty());
        self.redact(lines.unwrap_or(text))
    }

    fn occurrences(&self, text: &[u8]) -> Occurrences {
        let needles = self.registry.needles();
        occurrences(needles.iter().map(Arc::as_ref), text)
    }
}

impl Redactor for LogRedactor {
    /// Known secrets first. A rule stops at characters that a secret may hold (`;`, `@`, a quote): it would mask the start
    /// of one and leave the rest, which then no longer matches. They become a marker that the rules still read as part of
    /// a value, so a longer credential around one is masked whole too.
    fn redact(&self, text: &str) -> String {
        let found = self.occurrences(text.as_bytes());
        let marked = replace_with_marker(&found.ranges, text.as_bytes());
        let marked = String::from_utf8_lossy(&marked).into_owned();
        self.rules.apply(marked).replace(MARKER, MASK)
    }
}
