//! Output that arrives in pieces.

use std::sync::{Arc, LazyLock};

use kinhin_core::redact::{ChunkedOutput, LogRedactor};
use kinhin_domain::Redactor;
use proptest::prelude::*;

use crate::knowing;

fn output(secrets: &[&str]) -> ChunkedOutput {
    ChunkedOutput::new(Arc::new(knowing(secrets)))
}

#[test]
fn text_is_shown_once_its_line_is_complete() {
    let mut output = output(&["first-line\nsecond-line"]);
    for (chunk, shown) in [
        ("tok", ""),
        ("en=abc", ""),
        ("def\nnext", "token=[REDACTED]\n"),
        ("\rfirst-line\n", "next\r"),
        ("other\n", "first-line\nother\n"),
        ("first-line\nsecond", ""),
        ("-line\n", "[REDACTED]\n"),
        // The last line break is inside a secret that is whole.
        ("a\nfirst-line\nsecond-line b", "a\n"),
        ("\n", "[REDACTED] b\n"),
        ("rest", ""),
    ] {
        assert_eq!(output.append(chunk), shown, "{chunk:?}");
    }
    assert_eq!(output.finish(), "rest");
}

#[test]
fn an_endless_line_is_shown_without_its_end() {
    let mut output = output(&["split-secret"]);
    let shown = output.append(&("x".repeat(70_000) + "split-"));
    assert_eq!(shown.len(), 70_000);
    assert_eq!(output.append("secret"), "");
    assert_eq!(output.finish(), "[REDACTED]");
}

/// Neither is held for ever.
#[test]
fn overlapping_copies_without_end_leave_no_piece() {
    for (secret, unit, end) in [
        ("-----abc-----", "-----abc", "-----\n"),
        ("==========", "========", " end\n"),
    ] {
        let mut output = output(&[secret]);
        let shown: String = (0..40).map(|_| output.append(&unit.repeat(1000))).collect();
        assert!(!shown.is_empty(), "everything is still held");
        let shown = shown + &output.append(end) + &output.finish();
        assert!(!shown.contains("abc") && !shown.contains("=="), "{shown:.200}");
        assert!(shown.len() < 1000 && shown.ends_with('\n'), "{shown:.200}");
    }
}

proptest! {
    /// Wherever the output is split, it reads as if it had come in one piece.
    #[test]
    fn the_chunks_do_not_matter(chunks in proptest::collection::vec("[ab\n]{0,6}", 0..12)) {
        // Compiling the rules takes far longer than using them.
        static REDACTOR: LazyLock<Arc<LogRedactor>> =
            LazyLock::new(|| Arc::new(knowing(&["abababab", "aab\naabb\n"])));
        let whole = REDACTOR.redact(&chunks.concat());
        let mut output = ChunkedOutput::new(Arc::clone(&REDACTOR));
        let shown: String = chunks.iter().map(|chunk| output.append(chunk)).collect();
        prop_assert_eq!(shown + &output.finish(), whole);
    }
}
