//! What goes in, and what comes out.

use std::error::Error;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, Reach, SystemRunner};
use kinhin_domain::{CategorizedError, ErrorCategory, Secret};
use tempfile::tempdir;
use tokio_util::sync::CancellationToken;

use crate::{run, script};

#[tokio::test]
async fn both_outputs_and_the_exit_code_are_returned() {
    let result = run(&script("echo out; echo err >&2; exit 3")).await.unwrap();
    assert_eq!(
        (result.exit_code, result.stdout.as_str(), result.stderr.as_str()),
        (3, "out\n", "err\n")
    );
}

#[tokio::test]
async fn the_input_reaches_the_command() {
    // Well past what a pipe holds.
    let big = "a".repeat(1_000_000);
    for (text, input, expected) in [
        ("cat", "secret script\nline 2\n", "secret script\nline 2\n"),
        ("wc -c | tr -d ' '", &big, "1000000\n"),
        // Not read at all.
        ("echo done", &big, "done\n"),
    ] {
        let command = Command {
            input: Some(Secret::new(input.as_bytes().to_vec())),
            ..script(text)
        };
        assert_eq!(run(&command).await.unwrap().stdout, expected, "{text}");
        assert!(!format!("{command:?}").contains("secret script"));
    }
    assert_eq!(
        run(&script("cat")).await.unwrap().stdout,
        "",
        "without input it reads nothing"
    );
}

#[tokio::test]
async fn it_gets_its_variables_besides_ours() {
    let variable = ("KINHIN_TEST_SECRET".to_owned(), Secret::new("hush".to_owned()));
    let command = Command {
        environment: [variable].into(),
        ..script("echo \"$KINHIN_TEST_SECRET ${PATH:+and ours}\"")
    };
    assert_eq!(run(&command).await.unwrap().stdout, "hush and ours\n");
    assert!(!format!("{command:?}").contains("hush"));
}

#[tokio::test]
async fn it_runs_in_its_directory() {
    let root = tempdir().unwrap();
    std::fs::write(root.path().join("here.txt"), "").unwrap();
    let command = Command {
        directory: Some(root.path().to_path_buf()),
        ..script("ls")
    };
    assert_eq!(run(&command).await.unwrap().stdout, "here.txt\n");
}

#[tokio::test]
async fn a_program_that_does_not_exist_is_a_launch_error() {
    let error = run(&Command::new("/nonexistent/binary-xyz", [""; 0]))
        .await
        .unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("Failed to launch process: /nonexistent/binary-xyz: "),
        "{error}"
    );
    assert!(error.source().is_some());
    assert_eq!(error.category(), ErrorCategory::Runtime);
}

/// Many at once, each so short that its last bytes arrive with its end.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn no_output_of_a_short_command_is_lost() {
    let mut runs = tokio::task::JoinSet::new();
    for _ in 0..8 {
        runs.spawn(async {
            for _ in 0..10 {
                let result = run(&script("echo out; echo err >&2; exit 1")).await.unwrap();
                assert_eq!((result.stdout.as_str(), result.stderr.as_str()), ("out\n", "err\n"));
            }
        });
    }
    while let Some(run) = runs.join_next().await {
        run.unwrap();
    }
}

#[tokio::test]
async fn output_is_handed_on_while_the_command_runs() {
    let command = script("echo first; sleep 1; echo second");
    let started = std::time::Instant::now();
    let mut pieces = Vec::new();
    let result = SystemRunner::new(Reach::Process)
        .stream(&command, &CancellationToken::new(), &mut |text| {
            pieces.push((text.to_owned(), started.elapsed()));
        })
        .await
        .unwrap();
    let [(first, early), (second, late)] = pieces.as_slice() else {
        panic!("{pieces:?}")
    };
    assert_eq!((first.as_str(), second.as_str()), ("first\n", "second\n"));
    assert!(*late > *early + Duration::from_millis(500), "{pieces:?}");
    assert_eq!(result.stdout, "first\nsecond\n");
}

/// Also for bytes that are no UTF-8, and for a character that never becomes complete.
#[tokio::test]
async fn the_pieces_add_up_to_the_result() {
    let command = script(
        r"printf 'a\377b\200\200c\342\202'; sleep 0.1; printf '\254z\360\237'; sleep 0.1; printf '\230\200!\342\202'",
    );
    let mut pieces = String::new();
    let result = SystemRunner::new(Reach::Process)
        .stream(&command, &CancellationToken::new(), &mut |text| pieces += text)
        .await
        .unwrap();
    assert_eq!(pieces, result.stdout);
    assert_eq!(result.stdout, "a\u{fffd}b\u{fffd}\u{fffd}c€z😀!\u{fffd}");
}

/// Each output has its own unfinished characters.
#[tokio::test]
async fn errors_are_handed_on_too_when_asked_for() {
    let text =
        r"printf 'a\342\202'; sleep 0.1; printf '\303' >&2; sleep 0.1; printf '\254'; sleep 0.1; printf '\251' >&2";
    for (streams_errors, expected) in [(true, "a€é"), (false, "a€")] {
        let command = Command {
            streams_errors,
            ..script(text)
        };
        let mut pieces = String::new();
        let result = SystemRunner::new(Reach::Process)
            .stream(&command, &CancellationToken::new(), &mut |text| pieces += text)
            .await
            .unwrap();
        assert_eq!(pieces, expected);
        assert_eq!((result.stdout.as_str(), result.stderr.as_str()), ("a€", "é"));
    }
}

#[tokio::test]
async fn output_past_the_limit_stops_the_command() {
    for (text, limit) in [
        ("exec yes", 100_000),
        ("exec yes >&2", 100_000),
        // Both count together, also when the command ends by itself.
        ("head -c 600 /dev/zero; head -c 600 /dev/zero >&2", 1_000),
    ] {
        let command = Command {
            output_limit: Some(limit),
            ..script(text)
        };
        let error = run(&command).await.unwrap_err();
        assert!(
            matches!(error, CommandError::OutputLimit(reported) if reported == limit),
            "{text}: {error}"
        );
    }
    let command = Command {
        output_limit: Some(1_000),
        ..script("head -c 1000 /dev/zero")
    };
    assert_eq!(run(&command).await.unwrap().stdout.len(), 1_000);
}

#[tokio::test]
async fn only_the_end_of_a_huge_output_is_kept() {
    let command = Command {
        retained_output: Some(1_000),
        ..script("head -c 5000000 /dev/zero | tr '\\0' a; echo END; echo ERR >&2")
    };
    let result = run(&command).await.unwrap();
    assert_eq!(result.stdout.len(), 1_000);
    assert!(result.stdout.ends_with("aaaEND\n"));
    assert_eq!(result.stderr, "ERR\n");
}
