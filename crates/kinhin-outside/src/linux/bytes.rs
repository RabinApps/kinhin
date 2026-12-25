//! Commands whose outputs go on byte for byte. `OutsideRunnerRelayShell.swift`.

use std::process::{ExitStatus, Stdio};

use async_trait::async_trait;
use kinhin_core::command::{Command, TIMED_OUT};
use kinhin_core::runtime_guard::check_start;
use tokio::io::{AsyncRead, AsyncReadExt as _, AsyncWriteExt as _};
use tokio::process::ChildStdin;
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::docker::ByteRunner;
use crate::frame::Stream;
use crate::step::StepOutput;

/// How much is read at once.
const PIECE: usize = 64 * 1024;

/// Runs them on this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemBytes;

#[async_trait]
impl ByteRunner for SystemBytes {
    async fn stream(
        &self,
        command: &Command,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        check_start(&command.program, &command.arguments);
        let mut process = tokio::process::Command::new(&command.program);
        process.args(&command.arguments);
        process.envs(command.environment.iter().map(|(name, value)| (name, value.expose())));
        process
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        // Whoever stops waiting ends it.
        let mut child = process.kill_on_drop(true).spawn()?;
        let input = command.input.as_ref().map(|input| input.expose().as_slice());
        let feed = feed(child.stdin.take(), input.unwrap_or_default());
        let (out, errors) = (child.stdout.take(), child.stderr.take());
        let work = async {
            // It has ended once nothing more can come.
            let outputs = async {
                tokio::join!(
                    pass_on(out, Stream::Stdout, output),
                    pass_on(errors, Stream::Stderr, output)
                )
            };
            let ((), ((), ()), status) = tokio::join!(feed, outputs, child.wait());
            status
        };
        let limited = cancel.run_until_cancelled(timeout(command.timeout, work)).await;
        match limited {
            None => Err(Error::Cancelled),
            Some(Err(_)) => Ok(TIMED_OUT),
            Some(Ok(status)) => Ok(status.as_ref().ok().and_then(ExitStatus::code).unwrap_or(1)),
        }
    }
}

/// Writes `input` and closes the pipe. A command that ends without reading it makes this fail, which is fine.
async fn feed(pipe: Option<ChildStdin>, input: &[u8]) {
    if let Some(mut pipe) = pipe
        && !input.is_empty()
    {
        let _ = pipe.write_all(input).await;
    }
}

async fn pass_on(mut pipe: Option<impl AsyncRead + Unpin>, stream: Stream, output: &dyn StepOutput) {
    let mut data = Vec::with_capacity(PIECE);
    while let Some(open) = &mut pipe
        && open.read_buf(&mut data).await.is_ok_and(|count| count > 0)
    {
        output.write(stream, &data).await;
        data.clear();
    }
}
