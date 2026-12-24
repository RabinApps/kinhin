//! Text made safe for a terminal: `TerminalSanitizerTests` and `TerminalTextTests` in Swift.
#![cfg(test)]

use kinhin_core::terminal::{Keep, TerminalSanitizer, sanitize};
use proptest::prelude::*;

fn clean_with(keep: Keep, pieces: &[&str]) -> String {
    let mut sanitizer = TerminalSanitizer::new(keep);
    let mut cleaned: String = pieces.iter().map(|piece| sanitizer.append(piece)).collect();
    cleaned.push_str(sanitizer.finish());
    cleaned
}

fn clean(pieces: &[&str]) -> String {
    clean_with(Keep::default(), pieces)
}

fn characters(text: &str) -> Vec<String> {
    text.chars().map(String::from).collect()
}

fn clean_by_character(text: &str) -> String {
    let characters = characters(text);
    clean(&characters.iter().map(String::as_str).collect::<Vec<_>>())
}

// MARK: a task's own output

/// `testStripsEscapeSequencesAndControlsButKeepsText`, and what each state does with an unexpected character.
#[test]
fn escape_sequences_and_controls_go_and_text_stays() {
    for (input, expected) in [
        ("a\u{1B}]52;c;ZXZpbA==\u{07}b", "ab"),
        ("a\u{1B}]0;title\u{1B}\\b", "ab"),
        ("a\u{1B}[2J\u{1B}[10;5H\u{1B}[?1049hb", "ab"),
        ("a\u{1B}Pq#0\u{1B}\\b\u{1B}_x\u{1B}\\c", "abc"),
        ("a\u{1B}c\u{1B}(0b", "ab"),
        ("a\u{9B}2Jb\u{9D}52;c;eA==\u{9C}c\u{85}", "abc"),
        ("a\u{07}\u{08}\u{0B}\u{0C}\u{0E}\u{7F}\u{00}b", "ab"),
        ("one\ttwo\r\nthree é 🎉\n", "one\ttwo\r\nthree é 🎉\n"),
        ("a\u{1B}[>4;2mb", "ab"),
        // A cancelled sequence, and a string that another sequence interrupts.
        ("a\u{1B}[3\u{18}b\u{1B}[3\u{1A}c", "abc"),
        ("a\u{1B}]0;title\u{1B}[2Jb", "ab"),
        // Not ASCII, so not the end of a sequence but text.
        ("a\u{1B}[3é\u{1B}é", "aéé"),
        // A backslash inside a string ends it only after an escape.
        ("a\u{1B}]0;C:\\x\u{07}b", "ab"),
    ] {
        assert_eq!(clean(&[input]), expected, "{input:?}");
        assert_eq!(clean_by_character(input), expected, "split {input:?}");
    }
}

/// `testKeepsColourAndResetsItAtTheEnd`
#[test]
fn colour_is_kept_and_turned_off_at_the_end() {
    for (pieces, expected) in [
        (&["\u{1B}[1;3", "1mred\u{1B}", "[0m"][..], "\u{1B}[1;31mred\u{1B}[0m"),
        (&["\u{1B}[8mhidden"], "\u{1B}[8mhidden\u{1B}[0m"),
        (&["\u{9B}32mok\u{9B}m"], "\u{1B}[32mok\u{1B}[m"),
    ] {
        assert_eq!(clean(pieces), expected);
    }
}

#[test]
fn a_colour_sequence_longer_than_any_real_one_is_removed() {
    let longest = format!("\u{1B}[{}m", "1".repeat(64));
    assert_eq!(clean(&[&longest]), format!("{longest}\u{1B}[0m"));
    for length in [65, 1_000] {
        let too_long = format!("a\u{1B}[{}mb", "1".repeat(length));
        assert_eq!(clean(&[&too_long]), "ab", "{length} digits");
    }
}

#[test]
fn a_finished_sanitizer_starts_afresh_with_the_same_settings() {
    let mut sanitizer = TerminalSanitizer::new(Keep {
        colors: true,
        carriage_returns: false,
    });
    assert_eq!(sanitizer.append("\u{1B}[31mred\u{1B}]0;never ends"), "\u{1B}[31mred");
    assert_eq!(sanitizer.finish(), "\u{1B}[0m");

    assert_eq!(sanitizer.append("plain\r\u{1B}[1m"), "plain\u{1B}[1m");
    assert_eq!(sanitizer.append("\u{1B}[0m"), "\u{1B}[0m");
    assert_eq!(sanitizer.finish(), "");
}

/// `testAnUnterminatedStringDoesNotSwallowTheRestOfTheLog`
#[test]
fn a_string_without_an_end_does_not_swallow_the_next_line() {
    assert_eq!(clean(&["a\u{1B}]52;c;never ends", "\nnext\n"]), "a\nnext\n");
}

/// Swift's behaviour (`TerminalSanitizer.swift`, `consume`), as a terminal does it: a control inside a sequence takes
/// effect and the sequence goes on, so it ends with the first character of the next line.
#[test]
fn an_escape_at_the_end_of_a_line_takes_the_next_character_with_it() {
    assert_eq!(clean(&["a\u{1B}\nbc"]), "a\nc");
    assert_eq!(clean(&["a\u{1B}]0;title\u{1B}\nbc"]), "a\nc");
}

/// `PipelineLogText` keeps carriage returns, to find what a line showed last, but no colours.
#[test]
fn colours_and_carriage_returns_are_kept_separately() {
    let text = "\u{1B}[31m10%\r20%\u{1B}[0m";
    for (colors, carriage_returns, expected) in [
        (true, true, text),
        (true, false, "\u{1B}[31m10%20%\u{1B}[0m"),
        (false, true, "10%\r20%"),
        (false, false, "10%20%"),
    ] {
        let keep = Keep {
            colors,
            carriage_returns,
        };
        assert_eq!(clean_with(keep, &[text]), expected, "{keep:?}");
    }
}

// MARK: text from a forge or a model

/// The cases of `TerminalTextTests`, by its test names.
#[test]
fn nothing_but_text_line_breaks_and_tabs_is_left() {
    for (input, expected) in [
        // testStripsEscapeSequencesIncludingColours
        ("a\u{1B}[31mred\u{1B}[0mb", "aredb"),
        ("a\u{1B}]0;pwned title\u{07}b", "ab"),
        (
            "a\u{1B}]8;;https://evil.example\u{1B}\\link\u{1B}]8;;\u{1B}\\b",
            "alinkb",
        ),
        ("a\u{1B}]52;c;ZXZpbA==\u{07}b", "ab"),
        ("a\u{1B}[2J\u{1B}[H\u{1B}[?1049hb", "ab"),
        // testStripsEightBitC1Controls
        ("a\u{9B}31mred\u{9B}0mb", "aredb"),
        ("a\u{9D}0;title\u{9C}b", "ab"),
        ("a\u{85}\u{80}\u{81}b", "ab"),
        // testUnterminatedOSCDoesNotSwallowTheNextLine
        ("a\u{1B}]0;never ends\nnext line", "a\nnext line"),
        ("a\u{1B}]0;never ends", "a"),
        // testStripsLoneControlsAndSeparators
        ("a\u{00}b\u{07}c\u{08}d\u{7F}e\u{1B}", "abcde"),
        ("ok\rfake", "okfake"),
        ("a\u{2028}b\u{2029}c", "a b c"),
        // testStripsBidiOverridesAndIsolates
        ("a\u{202E}gpj.exe\u{202C}b", "agpj.exeb"),
        ("a\u{2066}b\u{2067}c\u{2068}d\u{2069}", "abcd"),
        ("a\u{1B}\u{202E}b", "ab"),
        // testKeepsNewlinesTabsAndOrdinaryUnicode
        (
            "one\ttwo\nthree é 日本語 👨‍👩‍👧‍👦 🎉 🇯🇵 العربية",
            "one\ttwo\nthree é 日本語 👨‍👩‍👧‍👦 🎉 🇯🇵 العربية",
        ),
        ("", ""),
    ] {
        assert_eq!(sanitize(input), expected, "{input:?}");
    }
}

/// Text in which sequences, whole and broken, are likely.
fn hostile() -> impl Strategy<Value = String> {
    let piece = prop_oneof![
        any::<char>().prop_map(String::from),
        "[\u{1B}\u{07}\u{18}\u{80}-\u{9F}\\[\\]\\\\;:?0-9mP\n\r\t\u{2028}\u{202E}]",
        Just("\u{1B}[31m".to_owned()),
        Just("\u{1B}]0;t\u{1B}\\".to_owned()),
    ];
    prop::collection::vec(piece, 0..40).prop_map(|pieces| pieces.concat())
}

proptest! {
    #[test]
    fn no_control_character_survives(text in hostile()) {
        let cleaned = sanitize(&text);
        prop_assert!(!cleaned.contains(|c: char| c.is_control() && c != '\n' && c != '\t'), "{:?}", cleaned);
        prop_assert_eq!(sanitize(&cleaned), cleaned);
    }

    #[test]
    fn where_the_text_is_split_makes_no_difference(text in hostile()) {
        prop_assert_eq!(clean_by_character(&text), clean(&[&text]));
    }
}
