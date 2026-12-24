//! Swift's notions of text, where Rust's differ.

/// `trimmingCharacters(in: .whitespaces)`: spaces and tabs, not line breaks.
pub(crate) fn trim_spaces(text: &str) -> &str {
    let is_line_break = |character: char| matches!(character, '\n'..='\r' | '\u{85}' | '\u{2028}' | '\u{2029}');
    text.trim_matches(|character: char| character.is_whitespace() && !is_line_break(character))
}

/// Whether `text` is not empty, starts with a character `first` accepts and has only characters `rest` accepts.
pub(crate) fn is_word(text: &str, first: impl Fn(char) -> bool, rest: impl Fn(char) -> bool) -> bool {
    text.starts_with(first) && text.chars().all(rest)
}

/// Whether `text` is a name of letters and digits of any script, `.`, `_` and `-`, and not empty.
pub(crate) fn is_tame(text: &str) -> bool {
    let is_allowed = |c: char| c.is_alphanumeric() || "._-".contains(c);
    is_word(text, is_allowed, is_allowed)
}

/// The same labels without regard to case, sorted and each once: two label sets are the same when these are.
pub(crate) fn label_set<S: AsRef<str>>(labels: &[S]) -> std::collections::BTreeSet<String> {
    labels.iter().map(|label| label.as_ref().to_lowercase()).collect()
}

/// Whether `labels` has `label`, without regard to case.
pub(crate) fn has_label(labels: &[String], label: &str) -> bool {
    let label = label.to_lowercase();
    labels.iter().any(|other| other.to_lowercase() == label)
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
    fn a_word_has_a_first_character() {
        let is_word = |text| is_word(text, |c| c.is_ascii_alphabetic(), |c| c.is_ascii_alphanumeric());
        assert!(is_word("a1"));
        assert!(!is_word("1a"));
        assert!(!is_word("a-"));
        assert!(!is_word(""));
    }
}
