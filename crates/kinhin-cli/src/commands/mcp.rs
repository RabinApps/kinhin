//! `mcp`: a server of the Model Context Protocol on standard input and output, for agents. `MCPCommand.swift`.
//!
//! | Module | What it does |
//! |---|---|
//! | `lines` | Reads the messages, none of which can fill the memory |
//! | `server` | JSON-RPC: what a message asks, and what is answered |
//! | `tools` | What a client can call: a part of the commands, none of which prints here |
//! | `scrub` | Takes tokens and control characters out of every answer |

mod lines;
mod scrub;
mod server;
mod tools;

use tokio::sync::mpsc::channel;
use tokio::task::spawn_blocking;

use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;
use server::Server;
use tools::{Tool, Tools};

/// Answers until the client closes standard input. Ctrl-C ends the process at once: nothing here has to be put back.
pub(super) async fn run(mut machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let input = machine.input();
    let server = Server(Tools::new(machine)?);
    let count = Tool::ALL.len();
    output.note(&format!(
        "kinhin mcp: serving {count} tools on stdio (JSON-RPC over stdin/stdout)"
    ));
    // One at a time: whoever sends more waits.
    let (send, mut messages) = channel(1);
    let read = move || {
        let take = |line| send.blocking_send(line).is_ok();
        input.with_rest(|input| lines::read(input, lines::LIMIT, take));
    };
    let reading = spawn_blocking(read);
    while let Some(line) = messages.recv().await {
        if let Some(answer) = server.answer(line, output).await {
            output.print_message(&answer);
        }
    }
    // It has ended, or nobody could hear it.
    drop(reading.await);
    Ok(0)
}
