//! Swift's notions of a line break and of white space, which differ from Rust's `lines` and `trim`.

/// `Character.isNewline`.
pub(crate) const fn is_newline(character: char) -> bool {
    matches!(character, '\n'..='\r' | '\u{85}' | '\u{2028}' | '\u{2029}')
}

/// `trimmingCharacters(in: .whitespaces)`: spaces and tabs, not line breaks.
pub(crate) fn trim_spaces(text: &str) -> &str {
    text.trim_matches(|character: char| character.is_whitespace() && !is_newline(character))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trimming_keeps_line_breaks() {
        assert_eq!(trim_spaces("\t\u{a0} a b \u{3000}"), "a b");
        assert_eq!(trim_spaces(" a \n"), "a \n");
    }

    #[test]
    fn every_swift_newline_counts() {
        assert!("\n\r\u{b}\u{c}\u{85}\u{2028}\u{2029}".chars().all(is_newline));
        assert!(!" \ta".chars().any(is_newline));
    }
}
