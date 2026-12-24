//! The scripted machine answers as the real one does for the same outcome.
#![cfg(test)]

use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_testkit::command::{FakeRunner, Reply};
use tokio_util::sync::CancellationToken;

#[tokio::test]
async fn replies_come_in_turn_and_the_last_one_stays() {
    let runner = FakeRunner::new();
    runner.on("print", [Reply::fails(3, "not yet"), Reply::says("running")]);
    runner.on("nothing", []);
    let run = async |argument: &str| {
        let command = Command::new("/bin/tool", ["-v", argument]);
        runner.run(&command, &CancellationToken::new()).await.unwrap()
    };

    let first = run("print").await;
    assert_eq!((first.exit_code, first.stderr.as_str()), (3, "not yet"));
    for _ in 0..2 {
        assert_eq!(run("print").await.stdout, "running");
    }
    for argument in ["nothing", "else"] {
        let result = run(argument).await;
        assert!(result.succeeded() && result.stdout.is_empty());
    }
    assert_eq!(runner.calls().len(), 5);
    assert_eq!(runner.calls()[4], ["/bin/tool", "-v", "else"]);
}

#[tokio::test]
async fn a_command_can_be_missing_or_run_until_it_is_cancelled() {
    let runner = FakeRunner::new();
    runner.on("missing", [Reply::Missing]);
    runner.on("hangs", [Reply::Hangs]);
    let cancel = CancellationToken::new();

    let missing = runner.run(&Command::new("tool", ["missing"]), &cancel).await;
    assert_eq!(
        missing.unwrap_err().to_string(),
        "Failed to launch process: tool: No such file or directory (os error 2)"
    );
    cancel.cancel();
    let hung = runner.run(&Command::new("tool", ["hangs"]), &cancel).await;
    assert!(matches!(hung, Err(CommandError::Cancelled)));
}
