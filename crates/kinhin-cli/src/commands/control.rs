//! `stop`, `pause` and `resume`.

use kinhin_daemon::{Client, Error};
use kinhin_schema::rpc::RpcMethod;
use serde::Serialize;

use crate::arguments::Format;
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Action {
    Stop,
    Pause,
    Resume,
}

/// What `--json` prints. `RunCommands.ControlResult`.
#[derive(Serialize)]
struct ControlResult<'a> {
    action: &'a str,
    message: &'a str,
    ok: bool,
}

impl Action {
    const fn method(self) -> RpcMethod {
        match self {
            Self::Stop => RpcMethod::Stop,
            Self::Pause => RpcMethod::Pause,
            Self::Resume => RpcMethod::Resume,
        }
    }

    const fn done(self) -> &'static str {
        match self {
            Self::Stop => "daemon fleet stopped",
            Self::Pause => "fleet paused",
            Self::Resume => "fleet resumed",
        }
    }

    const fn without_daemon(self) -> &'static str {
        match self {
            Self::Stop => "no daemon running; nothing to stop (if `kinhin start` runs elsewhere, Ctrl-C it there)",
            Self::Pause | Self::Resume => "no daemon running; pause/resume works while a daemon is active",
        }
    }
}

/// Has the daemon do it. Returns whether one runs, and what to say.
pub(super) async fn act(client: &Client, action: Action) -> Result<(bool, &'static str), Failure> {
    if !client.is_alive().await {
        return Ok((false, action.without_daemon()));
    }
    client.command(action.method(), None).await.map_err(refused)?;
    Ok((true, action.done()))
}

/// Exits with 0 when the daemon did it, 1 when there is none, and 4 when it refused.
pub(super) async fn run(machine: &Machine, action: Action, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let (ok, message) = act(&machine.client(), action).await?;
    if format.quiet {
        // The exit code is the answer.
    } else if format.json {
        output.print_json(&ControlResult {
            action: action.method().as_str(),
            message,
            ok,
        });
    } else {
        output.print(message);
    }
    Ok(if ok { 0 } else { NEEDS_ATTENTION })
}

/// A refusal in the daemon's own words.
pub(super) fn refused(error: Error) -> Failure {
    match error {
        Error::Rejected(why) => Failure::new(why, RUNTIME),
        error => error.into(),
    }
}
