//! Text from someone else, shown so that nothing in it can hide. `VisibleText.swift`.
//!
//! [`sanitize`](kinhin_core::terminal::sanitize) removes what could drive a terminal. Here it is spelled out
//! (`<U+001B>`), because the reader has to judge the text itself: a script that will run as an administrator, in which an
//! escape sequence could blank out a line and a mark for the direction could reorder one.

use super::pattern::{Pattern, is_match, pattern};

/// What draws nothing, or another thing than it is: control and format characters, separators, characters without a
/// meaning of their own, spaces that are none, fillers and variation selectors, and the blank Braille cell.
static HIDDEN: Pattern =
    pattern!(r"[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Co}\p{Cn}\p{Default_Ignorable_Code_Point}\u{2800}[\p{Zs}--\x20]]");

/// `text` with every character that is invisible or reorders others written as its code. Line breaks and tabs stay.
#[must_use]
pub fn visible(text: &str) -> String {
    let show = |character: char| {
        if matches!(character, '\n' | '\t') || !is_hidden(character) {
            character.to_string()
        } else {
            format!("<U+{:04X}>", u32::from(character))
        }
    };
    text.chars().map(show).collect()
}

/// The lines of `text`, numbered as in an editor. Only a line feed ends one, so that a carriage return shows.
#[must_use]
pub fn numbered_lines(text: &str) -> Vec<String> {
    let mut lines: Vec<_> = text.split('\n').collect();
    if lines.len() > 1 && lines.last().is_some_and(|last| last.is_empty()) {
        lines.pop();
    }
    let width = lines.len().to_string().len();
    let numbered = (1_usize..).zip(lines);
    numbered
        .map(|(number, line)| format!("{number:>width$} | {}", visible(line)))
        .collect()
}

/// Whether `text` has none of the characters that [`visible`] would spell out, nor a line break or tab.
pub(super) fn is_plain(text: &str) -> bool {
    !is_match(&HIDDEN, text)
}

fn is_hidden(character: char) -> bool {
    // Most text is this, and it needs no table.
    !matches!(character, ' '..='~') && is_match(&HIDDEN, character.encode_utf8(&mut [0; 4]))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_hides_is_spelled_out() {
        assert!(HIDDEN.is_some());
        for (text, expected) in [
            ("plain text, café ☕ 日本", "plain text, café ☕ 日本"),
            ("a\n\tb", "a\n\tb"),
            ("a\r\u{1B}[2K", "a<U+000D><U+001B>[2K"),
            ("\u{202E}x\u{200B}\u{FEFF}", "<U+202E>x<U+200B><U+FEFF>"),
            ("\u{A0}\u{3000}", "<U+00A0><U+3000>"),
            ("\u{3164}\u{FE0F}\u{2800}", "<U+3164><U+FE0F><U+2800>"),
            ("\u{E000}\u{378}\u{2028}\u{E0041}", "<U+E000><U+0378><U+2028><U+E0041>"),
        ] {
            assert_eq!(visible(text), expected);
        }
        assert!(is_plain("a b"));
        assert!(!is_plain("a\tb"));
    }

    #[test]
    fn lines_are_numbered_as_in_an_editor() {
        assert_eq!(numbered_lines("a\nb\r\n"), ["1 | a", "2 | b<U+000D>"]);
        assert_eq!(numbered_lines(""), ["1 | "]);
        let ten = numbered_lines("x\n".repeat(10).as_str());
        assert_eq!(ten.first().map(String::as_str), Some(" 1 | x"));
        assert_eq!(ten.last().map(String::as_str), Some("10 | x"));
    }
}
