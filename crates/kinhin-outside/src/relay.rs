//! The side of a shim: it passes a call of the runner on to the helper and prints what comes back. Runs in the runner's
//! sandbox.

use std::io;

use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt};

use crate::frame::{Call, Frame, MAXIMUM_PAYLOAD, Stream, receive, send};

/// The socket of the helper and the call, from the arguments of kinhin's command after
/// [`RELAY_ARGUMENT`](crate::shims::RELAY_ARGUMENT).
///
/// # Errors
/// What to say when they are not there.
pub fn arguments(arguments: &[String]) -> Result<(&str, Call), &'static str> {
    let [socket, tool, arguments @ ..] = arguments else {
        return Err("needs a socket and a tool");
    };
    let call = Call {
        tool: tool.clone(),
        arguments: arguments.to_vec(),
    };
    Ok((socket, call))
}

/// Has the helper behind `stream` do `call`, and returns the exit status.
pub async fn relay(
    call: &Call,
    stream: &mut (impl AsyncRead + AsyncWrite + Unpin + Send),
    out: &mut (dyn AsyncWrite + Unpin + Send),
    errors: &mut (dyn AsyncWrite + Unpin + Send),
) -> u8 {
    let why = match exchange(call, stream, out, errors).await {
        Ok(status) => return status,
        Err(why) => why,
    };
    complain(errors, why).await;
    1
}

/// Says on `errors` why there is no answer.
pub async fn complain(errors: &mut (dyn AsyncWrite + Unpin + Send), why: &str) {
    // Nobody is left to hear that this failed.
    let _ = print(errors, format!("kinhin relay: {why}\n").as_bytes()).await;
}

async fn exchange(
    call: &Call,
    stream: &mut (impl AsyncRead + AsyncWrite + Unpin + Send),
    out: &mut (dyn AsyncWrite + Unpin + Send),
    errors: &mut (dyn AsyncWrite + Unpin + Send),
) -> Result<u8, &'static str> {
    const GONE: &str = "kinhin's helper went away";
    let request = serde_json::to_vec(call).unwrap_or_default();
    if request.len() > MAXIMUM_PAYLOAD {
        return Err("the command is too long");
    }
    let sent = send(stream, &Frame::Request(request)).await;
    sent.map_err(|_| GONE)?;
    loop {
        let (stream, data) = match receive(stream).await.map_err(|_| GONE)? {
            Frame::Exit(status) => return Ok(status),
            Frame::Request(_) => return Err("an answer it cannot read"),
            Frame::Output(stream, data) => (stream, data),
        };
        let written = match stream {
            Stream::Stdout => print(out, &data).await,
            Stream::Stderr => print(errors, &data).await,
        };
        written.map_err(|_| "its output is closed")?;
    }
}

/// Flushed at once, because the program ends with the exit status.
async fn print(target: &mut (dyn AsyncWrite + Unpin + Send), data: &[u8]) -> io::Result<()> {
    target.write_all(data).await?;
    target.flush().await
}
