//! Pieces of a long text for an error message.

use crate::knowing;

const SECRET: &str = "unprefixed0secret0value0of0some0length";

#[test]
fn a_text_is_masked_before_it_is_cut() {
    let redactor = knowing(&[SECRET]);
    for lead in 0..=60 {
        let start = ".".repeat(lead) + SECRET + " and more";
        let end = "more and ".to_owned() + SECRET + &".".repeat(lead);
        for shown in [
            redactor.excerpt(start.as_bytes(), 50),
            redactor.head(&start, 50),
            redactor.tail(&end, 50),
        ] {
            assert!(shown.len() <= 50, "{shown}");
            assert!(!shown.contains("unpre") && !shown.contains("ngth"), "{lead}: {shown}");
        }
    }
}

#[test]
fn a_cut_never_splits_a_character() {
    let redactor = knowing(&[]);
    // One character to a person, and 25 bytes.
    let family = "\u{1f468}\u{200d}\u{1f469}\u{200d}\u{1f467}\u{200d}\u{1f466}";
    let text = "e\u{301}".to_owned() + family + "xyz";
    assert_eq!(redactor.head(&text, 2), "e\u{301}".to_owned() + family);
    assert_eq!(redactor.tail(&text, 4), family.to_owned() + "xyz");
    assert_eq!(redactor.tail(&text, 9), text);
    assert_eq!(redactor.excerpt("éé".as_bytes(), 3), "é");
    assert_eq!(redactor.excerpt(b"\xff!", 10), "\u{fffd}!", "a body need not be text");
}

/// Only a part of a huge text is read, and its ends must not show a piece of a secret. Masking makes the text so much
/// shorter that they would.
#[test]
fn a_huge_text_of_secrets_shows_no_piece() {
    let secret = "start-".to_owned() + &"z".repeat(5000) + "-finish";
    let redactor = knowing(&[&secret]);
    for separator in [" ", "\n"] {
        let text = (secret.clone() + separator).repeat(40);
        for shown in [
            redactor.excerpt(text.as_bytes(), 16_000),
            redactor.head(&text, 16_000),
            redactor.tail(&text, 16_000),
        ] {
            assert!(shown.starts_with("[REDACTED]"), "{shown:.200}");
            assert!(!["start", "finish", "zz"].iter().any(|piece| shown.contains(piece)));
        }
    }
}

#[test]
fn the_end_of_a_huge_text_starts_with_a_whole_line() {
    let redactor = knowing(&[]);
    let lines: Vec<String> = (0..5000).map(|index| format!("line {index}")).collect();
    assert!(redactor.tail(&lines.join("\n"), 100).ends_with("line 4998\nline 4999"));

    let window = 16 * 1024;
    for (text, expected) in [
        ("cut\n".to_owned() + &"x".repeat(window), window),
        ("y".repeat(window) + "cut\n" + &"x".repeat(100), 100),
        // No line starts in the window: all of it.
        ("x".repeat(window + 100), window + 100),
        ("x".repeat(window + 100) + "\n", window + 101),
    ] {
        assert_eq!(redactor.tail(&text, usize::MAX).len(), expected);
    }
}

/// Its last character then also looks like the start of another copy. About one token in 16 is like that.
#[test]
fn a_secret_that_ends_as_it_starts_is_not_cut() {
    let redactor = knowing(&["2abcdefgh2"]);
    for (text, expected) in [
        ("line 2abcdefgh2", 5),
        ("line 2abc", 5),
        ("line 2abcdefgh2 ", 16),
        ("2abcdefgh2 2abcdefgh2", 11),
        ("", 0),
    ] {
        assert_eq!(redactor.showable(text), expected, "{text}");
    }
    let window = 16 * 1024;
    let text = "x".repeat(window - 11) + " 2abcdefgh2 and more";
    let shown = redactor.excerpt(text.as_bytes(), usize::MAX);
    assert!(shown.ends_with("xx "), "{:?}", shown.get(window - 20..));
}
