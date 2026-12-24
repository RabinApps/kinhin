//! The messages between a shim in the runner's sandbox and the helper outside: a kind, a length and that many bytes. A
//! shim sends one request, and gets output and then one exit status.
//!
//! The other side can send anything. A length over the limit is not believed, so no message takes more memory than
//! [`MAXIMUM_PAYLOAD`]. Whoever reads one also sets a deadline: a message that comes byte by byte must not hold a place.

use std::io;

use serde::{Deserialize, Serialize};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};

/// The most bytes one message may carry.
pub const MAXIMUM_PAYLOAD: usize = 1 << 20;

/// Which output of a command.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Stream {
    /// Standard output.
    Stdout,
    /// Standard error.
    Stderr,
}

/// What a shim was called as.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Call {
    /// `tart` or `sshpass`.
    pub tool: String,
    /// Its arguments.
    pub arguments: Vec<String>,
}

/// One message.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Frame {
    /// Some of what the command wrote.
    Output(Stream, Vec<u8>),
    /// How the command ended.
    Exit(u8),
    /// A [`Call`] as JSON. Not read here, because only the helper may trust it that far.
    Request(Vec<u8>),
}

/// `status` as the exit status of a program, which has eight bits. A failure never turns into a success on the way.
#[must_use]
pub fn exit_status(status: i32) -> u8 {
    match status {
        0 => 0,
        other => u8::try_from(other).unwrap_or(1),
    }
}

/// The messages that carry `data`.
pub fn output(stream: Stream, data: &[u8]) -> impl Iterator<Item = Frame> + '_ {
    let chunks = data.chunks(MAXIMUM_PAYLOAD);
    chunks.map(move |chunk| Frame::Output(stream, chunk.to_vec()))
}

/// Sends all of `frame`.
///
/// # Errors
/// When the other side is gone, or the message is too long to be one.
pub async fn send(writer: &mut (dyn AsyncWrite + Unpin + Send), frame: &Frame) -> io::Result<()> {
    let (kind, payload) = match frame {
        Frame::Output(Stream::Stdout, data) => (1, data.as_slice()),
        Frame::Output(Stream::Stderr, data) => (2, data.as_slice()),
        Frame::Exit(status) => (3, std::slice::from_ref(status)),
        Frame::Request(data) => (4, data.as_slice()),
    };
    let length = u32::try_from(payload.len()).ok();
    let length = length.filter(|_| payload.len() <= MAXIMUM_PAYLOAD);
    let length = length.ok_or(io::ErrorKind::InvalidInput)?;
    let mut bytes = vec![kind];
    bytes.extend(length.to_be_bytes());
    bytes.extend(payload);
    writer.write_all(&bytes).await
}

/// Waits for one whole message.
///
/// # Errors
/// At the end of the stream ([`io::ErrorKind::UnexpectedEof`]) and for anything malformed.
pub async fn receive(reader: &mut (dyn AsyncRead + Unpin + Send)) -> io::Result<Frame> {
    let mut header = [0; 5];
    reader.read_exact(&mut header).await?;
    let [kind, length @ ..] = header;
    let length = usize::try_from(u32::from_be_bytes(length)).unwrap_or(usize::MAX);
    let malformed = || io::Error::from(io::ErrorKind::InvalidData);
    if length > MAXIMUM_PAYLOAD || !(1..=4).contains(&kind) {
        return Err(malformed());
    }
    let mut payload = vec![0; length];
    reader.read_exact(&mut payload).await?;
    match (kind, payload.as_slice()) {
        (1, _) => Ok(Frame::Output(Stream::Stdout, payload)),
        (2, _) => Ok(Frame::Output(Stream::Stderr, payload)),
        (3, [status]) => Ok(Frame::Exit(*status)),
        (4, _) => Ok(Frame::Request(payload)),
        _ => Err(malformed()),
    }
}
