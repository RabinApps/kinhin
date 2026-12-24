//! Text from an untrusted program, made safe for a terminal. Ported from `TerminalSanitizer.swift` and
//! `TerminalText.swift`.

use std::mem;

/// The longest parameters of a colour sequence that is kept, in bytes.
const PARAMETER_LIMIT: usize = 64;

/// Makes text that a forge, a model or a runner wrote (a job or branch name, an error body, a log line) safe to print on
/// the user's terminal and to hand to an agent. No escape sequence is left, colours included, no control character apart
/// from line breaks and tabs, no bidirectional override and no line separator. Ordinary Unicode (CJK, emoji, joiners)
/// stays.
#[must_use]
pub fn sanitize(text: &str) -> String {
    // Without colours there is nothing to turn off at the end, so `finish` would add nothing.
    TerminalSanitizer::new(Keep {
        colors: false,
        carriage_returns: false,
    })
    .append(text)
}

/// What a [`TerminalSanitizer`] leaves in besides plain text. The default, both, is what a task's own output may use.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Keep {
    /// Colours and other attributes (SGR sequences).
    pub colors: bool,
    /// Carriage returns.
    pub carriage_returns: bool,
}

impl Default for Keep {
    fn default() -> Self {
        Self {
            colors: true,
            carriage_returns: true,
        }
    }
}

/// Removes what could drive a terminal from text that arrives in pieces, which may split a sequence: escape sequences
/// (clipboard writes, cursor movement, titles), C0 and C1 control characters (8-bit CSI and OSC included), DEL, line and
/// paragraph separators and bidirectional overrides. Tabs and line breaks stay. For a whole text, use [`sanitize`].
#[derive(Clone, Debug, Default)]
pub struct TerminalSanitizer {
    keep: Keep,
    state: State,
    /// A colour or attribute kept in the output is still on.
    styled: bool,
}

#[derive(Clone, Debug, Default)]
enum State {
    #[default]
    Ground,
    /// After `ESC`.
    Escape,
    /// After `ESC` and one or more intermediate bytes, such as `ESC (`.
    Intermediate,
    /// After `ESC [`: the parameters so far.
    Csi(String),
    /// Inside OSC, DCS, SOS, PM or APC.
    Text {
        /// After an `ESC`, which may start the terminator.
        escaped: bool,
    },
}

impl TerminalSanitizer {
    /// A sanitizer at the start of a text.
    #[must_use]
    pub fn new(keep: Keep) -> Self {
        Self {
            keep,
            ..Self::default()
        }
    }

    /// The next piece of the text, without what is removed.
    #[must_use]
    pub fn append(&mut self, piece: &str) -> String {
        let mut result = String::with_capacity(piece.len());
        for character in piece.chars() {
            self.consume(character, &mut result);
        }
        result
    }

    /// What to write when the text has ended: turns off any colour or attribute it left on. The sanitizer is then ready
    /// for another text.
    #[must_use]
    pub fn finish(&mut self) -> &'static str {
        let ended = mem::replace(self, Self::new(self.keep));
        if ended.styled { "\u{1B}[0m" } else { "" }
    }

    fn consume(&mut self, character: char, result: &mut String) {
        match self.state {
            // Not the terminator after all: this `ESC` starts a sequence of its own.
            State::Text { escaped: true } if character != '\\' => self.state = State::Escape,
            State::Text { escaped } => return self.skip_text(escaped, character, result),
            State::Ground | State::Escape | State::Intermediate | State::Csi(_) => {}
        }
        match character {
            '\t' | '\n' => result.push(character),
            '\r' if self.keep.carriage_returns => result.push(character),
            '\u{1B}' => self.state = State::Escape,
            '\u{18}' | '\u{1A}' => self.state = State::Ground,
            '\0'..='\u{1F}' | '\u{7F}' => {}
            '\u{9B}' => self.state = State::Csi(String::new()),
            '\u{90}' | '\u{98}' | '\u{9D}'..='\u{9F}' => self.state = State::Text { escaped: false },
            '\u{80}'..='\u{9F}' => self.state = State::Ground,
            _ => self.printable(character, result),
        }
    }

    fn skip_text(&mut self, escaped: bool, character: char, result: &mut String) {
        match character {
            '\u{1B}' => self.state = State::Text { escaped: true },
            '\u{07}' | '\u{18}' | '\u{1A}' | '\u{9C}' => self.state = State::Ground,
            '\\' if escaped => self.state = State::Ground,
            // No terminator by the end of the line: do not swallow the rest of the log.
            '\n' => {
                self.state = State::Ground;
                result.push(character);
            }
            _ => {}
        }
    }

    fn printable(&mut self, character: char, result: &mut String) {
        match mem::take(&mut self.state) {
            State::Ground | State::Text { .. } => push_visible(character, result),
            State::Escape if character == '[' => self.state = State::Csi(String::new()),
            State::Escape if matches!(character, ']' | 'P' | 'X' | '^' | '_') => {
                self.state = State::Text { escaped: false };
            }
            State::Escape | State::Intermediate => {
                if matches!(character, ' '..='/') {
                    self.state = State::Intermediate;
                } else if !character.is_ascii() {
                    push_visible(character, result);
                }
            }
            State::Csi(mut parameters) => {
                if matches!(character, ' '..='?') {
                    // One over the limit marks the sequence as too long to keep.
                    if parameters.len() <= PARAMETER_LIMIT {
                        parameters.push(character);
                    }
                    self.state = State::Csi(parameters);
                } else if !character.is_ascii() {
                    push_visible(character, result);
                } else if character == 'm' && self.keep.colors && is_style(&parameters) {
                    result.push_str("\u{1B}[");
                    result.push_str(&parameters);
                    result.push('m');
                    self.styled = !matches!(parameters.as_str(), "" | "0");
                }
            }
        }
    }
}

fn is_style(parameters: &str) -> bool {
    parameters.len() <= PARAMETER_LIMIT && parameters.bytes().all(|byte| matches!(byte, b'0'..=b'9' | b';' | b':'))
}

fn push_visible(character: char, result: &mut String) {
    match character {
        // They start a new line in many viewers: a fake row.
        '\u{2028}' | '\u{2029}' => result.push(' '),
        // Bidirectional overrides and isolates reorder the text around them (a spoofed name or path).
        '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}' => {}
        _ => result.push(character),
    }
}
