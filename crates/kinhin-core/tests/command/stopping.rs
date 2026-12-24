//! Commands that are stopped.

use std::time::{Duration, Instant};

use kinhin_core::command::{Command, CommandError, CommandRunner, Reach, TIMED_OUT};
use kinhin_domain::Secret;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::{quick, script};

/// Runs `command` and cancels it after `delay`.
async fn cancel_after(delay: Duration, reach: Reach, command: &Command) -> Result<i32, CommandError> {
    let cancel = CancellationToken::new();
    let runner = quick(reach);
    let (result, ()) = tokio::join!(runner.run(command, &cancel), async {
        sleep(delay).await;
        cancel.cancel();
    });
    result.map(|result| result.exit_code)
}

fn unread_input() -> Command {
    Command {
        input: Some(Secret::new(vec![b'a'; 4_000_000])),
        ..script("exec sleep 30")
    }
}

#[tokio::test]
async fn a_command_that_runs_too_long_is_stopped() {
    for command in [script("exec sleep 30"), unread_input()] {
        let command = Command {
            timeout: Duration::from_millis(300),
            ..command
        };
        let started = Instant::now();
        let result = quick(Reach::Process)
            .run(&command, &CancellationToken::new())
            .await
            .unwrap();
        assert_eq!(result.exit_code, TIMED_OUT);
        assert!(started.elapsed() < Duration::from_secs(10));
    }
}

#[tokio::test]
async fn a_cancelled_command_is_stopped() {
    for command in [script("exec sleep 30"), unread_input()] {
        let started = Instant::now();
        let error = cancel_after(Duration::from_millis(300), Reach::Process, &command)
            .await
            .unwrap_err();
        assert!(matches!(error, CommandError::Cancelled), "{error}");
        assert_eq!(error.to_string(), "cancelled");
        assert!(started.elapsed() < Duration::from_secs(10));
    }
}

#[tokio::test]
async fn cancelling_later_changes_nothing() {
    let code = cancel_after(Duration::from_secs(1), Reach::Process, &script("exit 4")).await;
    assert_eq!(code.unwrap(), 4);
}

/// What a command leaves behind holds its outputs open. The result does not wait for that.
#[tokio::test]
async fn a_process_left_behind_does_not_hold_the_result() {
    for reach in [Reach::Process, Reach::Group] {
        let started = Instant::now();
        let result = quick(reach)
            .run(
                &script("sleep 8 & echo out; echo err >&2; exit 3"),
                &CancellationToken::new(),
            )
            .await
            .unwrap();
        assert_eq!(
            (result.exit_code, result.stdout.as_str(), result.stderr.as_str()),
            (3, "out\n", "err\n")
        );
        assert!(started.elapsed() < Duration::from_secs(5), "{reach:?}");
    }
}

#[tokio::test]
async fn cancelling_while_the_outputs_end_returns_at_once() {
    let mut runner = quick(Reach::Group);
    runner.drain = Duration::from_mins(1);
    let cancel = CancellationToken::new();
    let command = script("sleep 8 &");
    let started = Instant::now();
    let (result, ()) = tokio::join!(runner.run(&command, &cancel), async {
        sleep(Duration::from_millis(500)).await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(CommandError::Cancelled)), "{result:?}");
    assert!(started.elapsed() < Duration::from_secs(5));
}
