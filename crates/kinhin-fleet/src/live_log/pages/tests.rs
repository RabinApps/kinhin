//! `GuestLogBufferTests` and `GuestLogBufferHostileTests`.

use kinhin_core::redact::LogRedactor;

use super::*;

const ALL: Wanted = Wanted {
    runner: None,
    since: None,
    only_current: false,
};
const CURRENT: Wanted = Wanted {
    only_current: true,
    ..ALL
};

fn of(runner: usize) -> Wanted {
    Wanted {
        runner: Some(runner),
        ..ALL
    }
}

fn at(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(seconds).unwrap()
}

fn redactor() -> LogRedactor {
    let redactor = LogRedactor::new().unwrap();
    redactor.register_registration_secret("registration-secret-value");
    redactor
}

/// The pages after each of `chunks` arrived. `@` stands for the start of a header.
fn pages(limit: usize, chunks: &[&str]) -> Pages {
    let redactor = redactor();
    let mut pages = Pages::new(limit);
    for chunk in chunks {
        let chunk = chunk.replace('@', "\u{1e}KINHIN-STEP ");
        pages.append(&chunk, at(1_000.0), &redactor);
    }
    pages
}

#[test]
fn output_is_sorted_by_page() {
    let two = "@1 1 a\none\n@2 2 b\ntwo\n@3 1 a\nmore\n";
    for (chunks, wanted, expected) in [
        // testFilesLinesBySectionAndStripsTimestamps
        (
            vec![
                "@1\n2026-12-01T10:00:00.1234567Z ##[group]Run\n",
                "@2\n2026-12-01T10:00:02Z two\n",
            ],
            ALL,
            "##[group]Run\n\ntwo\n",
        ),
        (vec!["@1\none\n@2\ntwo\n"], CURRENT, "two\n"),
        // testAPartialLineWaitsForItsNewlineAcrossChunks
        (vec!["@1\n2026-12-01T10:00:00Z hello wor"], ALL, "hello wo"),
        // Swift shows such a line as it arrived. The `r` above could start the secret too.
        (
            vec!["@1\ntoken registration-secret-value, then regis"],
            ALL,
            "token [REDACTED], then ",
        ),
        (vec!["@1\ntoken registration-secr"], ALL, "token "),
        (
            vec!["@1\ntoken registration-secr", "ets\n"],
            ALL,
            "token registration-secrets\n",
        ),
        (vec!["@1\n2026-12-01T10:00:00Z hello wor", "ld\n"], ALL, "hello world\n"),
        // testAHeaderCutByTheReadBoundaryIsStillRecognised
        (vec!["\u{1e}KINHIN-ST", "EP 3\nline\n"], ALL, "line\n"),
        // testTheSamePageAgainAppendsToItsSection
        (vec!["@1\na\n@2\nb\n@1\nc\n"], ALL, "b\n\na\nc\n"),
        (vec!["@1\na\n@2\nb\n@1\nc\n"], CURRENT, "a\nc\n"),
        // testRunnersOnOneVMKeepSeparateOutput
        (vec![two], of(1), "one\n\nmore\n"),
        (vec![two], of(2), "two\n"),
        (vec![two], of(3), ""),
        (vec![two], CURRENT, "more\n"),
        // testARunnerStartingAnotherJobLeavesTheOldJobsOutputBehind
        (vec!["@1 1 a\nold\n@2 2 x\nkept\n@3 1 b\nnew\n"], ALL, "kept\n\nnew\n"),
        // testAHeaderFromAnOlderScriptCountsAsRunnerOne
        (vec!["@1 1 a\nold\n@2\nlegacy\n"], of(1), "old\n\nlegacy\n"),
        // testOutputBeforeAnyHeaderIsDropped
        (vec!["stray\n"], ALL, ""),
        (vec!["stray\n@x\nstray\n\u{1e}other\nstray\n@1\nline\n"], ALL, "line\n"),
        // testSecretsAreRedactedBeforeStorage
        (vec!["@1\ntoken registration-secret-value\n"], ALL, "token [REDACTED]\n"),
        // testControlBytesAreStrippedFromStoredLines, testCarriageReturnsSurviveForProgressBars
        (
            vec!["@1\na\u{0}b\u{9b}31mc\u{7}d\u{1b}[31me\tf\u{7f}\r\n1%\r2%\n"],
            ALL,
            "ab31mcd\u{1b}[31me\tf\n1%\r2%\n",
        ),
        // Only a date and time is taken off.
        (
            vec!["@1\n12Z x\n2026-12-01T10:00:0xZ x\n2026-12-01TZ x\n9:30 Z x\n"],
            ALL,
            "12Z x\n2026-12-01T10:00:0xZ x\n2026-12-01TZ x\n9:30 Z x\n",
        ),
    ] {
        assert_eq!(pages(10_000, &chunks).text(wanted, &redactor()), expected, "{chunks:?}");
    }
}

/// `testPagesLastWrittenBeforeTheJobStartedAreLeftOut`,
/// `testAnEarlierJobsLastWriteJustBeforeTheNextJobStartsIsStillLeftOut`
#[test]
fn a_page_of_an_earlier_job_is_left_out() {
    let redactor = redactor();
    let mut pages = pages(10_000, &["@1 1 a\nprevious\n"]);
    pages.append("\u{1e}KINHIN-STEP 2 1 a\nthis\n", at(1_300.0), &redactor);
    for (since, expected) in [
        (1_000.0, "previous\n\nthis\n"),
        (1_001.0, "this\n"),
        (1_300.0, "this\n"),
        (1_400.0, ""),
    ] {
        let wanted = Wanted {
            since: Some(at(since)),
            ..of(1)
        };
        assert_eq!(pages.text(wanted, &redactor), expected, "{since}");
    }
}

/// `testARestartedStreamStartsItsOwnPagesAndTheTailResumes`,
/// `testAHeaderCutByAFailedStreamIsNotReadIntoTheNextStreamsFirst`
#[test]
fn another_stream_counts_its_pages_anew() {
    let redactor = redactor();
    let mut pages = pages(10_000, &["@1 1 a\nfirst\n", "\u{1e}KINHIN-ST"]);
    pages.begin_stream();
    pages.append("\u{1e}KINHIN-STEP 1 1 a\nsecond\n", at(1_000.0), &redactor);
    assert_eq!(pages.text(ALL, &redactor), "first\n\nsecond\n");
    assert_eq!(pages.text(CURRENT, &redactor), "second\n");
}

/// `testTheOldestOutputIsDroppedPastTheLimit`, `testOneChattyRunnerDoesNotEvictAnotherRunnersOutput`
#[test]
fn the_oldest_output_of_a_runner_goes_first() {
    let line = |text: &str| text.repeat(30);
    let (a, b) = (line("a"), line("b"));
    let two = format!("@1\n{a}\n@2\n{b}\n");
    assert_eq!(pages(40, &[&two]).text(ALL, &redactor()), format!("{b}\n"));
    assert_eq!(pages(62, &[&two]).text(ALL, &redactor()), format!("{a}\n\n{b}\n"));

    let chatty = format!("@1 2 q\nquiet\n@2 1 a\n{a}\n@3 1 a\n{a}\n@4 1 a\n{b}\n");
    let kept = pages(40, &[&chatty]);
    assert_eq!(kept.text(of(2), &redactor()), "quiet\n");
    assert_eq!(kept.text(of(1), &redactor()), format!("{b}\n"));

    // The one page there is loses its start, but not within a character.
    assert_eq!(pages(4, &["@1\nabcdef\n"]).text(ALL, &redactor()), "def\n");
    assert_eq!(pages(4, &["@1\na✓def\n"]).text(ALL, &redactor()), "def\n");
    assert_eq!(pages(4, &["@1\nabcdef"]).text(ALL, &redactor()), "abcdef");
}

/// `testARecordSeparatorFollowedByEndlessDataDoesNotGrowThePendingBuffer`,
/// `testANeverEndingLineWithNoRecordSeparatorIsBoundedToo`
#[test]
fn a_line_that_never_ends_is_bounded() {
    for start in ["", "\u{1e}"] {
        let endless = "é".repeat(5_000);
        let mut chunks = vec!["@1 1 job\n", start];
        chunks.extend([endless.as_str(); 100]);
        let pages = pages(10_000, &chunks);
        assert!(pages.pending.len() <= LONGEST_HEADER + 1);
        assert!(pages.text(ALL, &redactor()).len() < 40_000);
    }
}

/// `testAnOverlongMarkerIsOutputNotAHeaderAndLaterHeadersStillWork`
#[test]
fn what_is_too_long_for_a_header_is_output() {
    let long = format!("@9 {}", "z".repeat(1_000));
    let chunks = ["@1 1 job\n", &long, "\nafter\n@2 1 job\nreal\n"];
    let pages = pages(10_000, &chunks);
    assert_eq!(pages.text(CURRENT, &redactor()), "real\n");
    assert!(pages.text(ALL, &redactor()).ends_with("zz\nafter\n\nreal\n"));
}

/// `testLongHostileLinesAreRedactedQuicklyAndSecretsInThemAreMasked`
#[test]
fn a_secret_in_a_long_line_is_masked() {
    let secret = "ghp_abcdefghijklmnopqrstuvwxyz0123456789";
    let line = format!("@1\n{}{secret}{}\n", "token=".repeat(2_000), "a ".repeat(6_000));
    assert!(!pages(100_000, &[&line]).text(ALL, &redactor()).contains(secret));
}

/// A line that is filed in pieces is not cut through a secret, however long that is.
#[test]
fn a_piece_of_a_long_line_does_not_end_in_a_secret() {
    let before = "x".repeat(LONGEST_LINE - 6);
    let line = format!("@1\n{before} registration-secret-value and more");
    let expected = format!("{before} \n[REDACTED] and more\n");
    assert_eq!(pages(100_000, &[&line, "\n"]).text(ALL, &redactor()), expected);

    let secret = "0123456789".repeat(LONGEST_LINE / 5);
    let redactor = redactor();
    redactor.register_registration_secret(&secret);
    let mut pages = pages(100_000, &["@1\n"]);
    let (start, end) = secret.split_at(LONGEST_LINE + 5);
    pages.append(start, at(1_000.0), &redactor);
    assert_eq!(pages.text(ALL, &redactor), "");
    pages.append(&format!("{end}\n"), at(1_000.0), &redactor);
    assert_eq!(pages.text(ALL, &redactor), "[REDACTED]\n");
}
