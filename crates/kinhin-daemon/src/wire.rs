//! One JSON object and a line break each way.

use std::io;

use kinhin_schema::rpc::{RpcRequest, RpcResponse};
use serde_json::Value;
use tokio::io::{AsyncRead, AsyncReadExt};

/// Room for the next read. A request usually fits in the first.
const READ_BYTES: usize = 4096;

/// How reading a line ended.
#[derive(Debug)]
pub(crate) enum Frame {
    /// The bytes end with a line break.
    Line(Vec<u8>),
    /// The other side closed after these bytes, which can be none.
    Ended(Vec<u8>),
    /// More bytes than allowed came.
    TooLong,
    /// The connection broke.
    Failed(io::Error),
}

/// Reads until what came ends with a line break. Each side sends one line and then waits, so anything behind a line break
/// belongs to a line that will not parse. `limit` counts the line break.
pub(crate) async fn read_frame(stream: &mut (impl AsyncRead + Unpin + ?Sized), limit: usize) -> Frame {
    let mut buffer = Vec::new();
    loop {
        buffer.reserve(READ_BYTES);
        match stream.read_buf(&mut buffer).await {
            Err(error) => return Frame::Failed(error),
            Ok(0) => return Frame::Ended(buffer),
            Ok(_) if buffer.len() > limit => return Frame::TooLong,
            Ok(_) if buffer.ends_with(b"\n") => return Frame::Line(buffer),
            Ok(_) => {}
        }
    }
}

/// The line that carries `request`.
pub(crate) fn request_line(request: RpcRequest) -> Vec<u8> {
    line([
        ("id", Some(request.id.into())),
        ("method", Some(String::from(request.method).into())),
        ("payload", request.payload.map(|payload| String::from(payload).into())),
    ])
}

/// The line that carries `response`.
pub(crate) fn response_line(response: RpcResponse) -> Vec<u8> {
    line([
        ("error", response.error.map(Value::from)),
        ("id", Some(response.id.into())),
        ("ok", Some(response.ok.into())),
        ("payload", response.payload.map(|payload| String::from(payload).into())),
    ])
}

/// The members that have a value as Swift writes them: sorted by name (list them so), with escaped slashes.
fn line<const N: usize>(members: [(&str, Option<Value>); N]) -> Vec<u8> {
    let object = members
        .into_iter()
        .filter_map(|(name, value)| value.map(|value| (name.to_owned(), value)))
        .collect();
    let mut text = Value::Object(object).to_string().replace('/', "\\/");
    text.push('\n');
    text.into_bytes()
}

/// Why JSON was not accepted, without quoting it as `serde_json` does: it can hold a token.
pub(crate) fn describe(error: &serde_json::Error) -> String {
    format!(
        "{:?} error at line {} column {}",
        error.classify(),
        error.line(),
        error.column()
    )
}

#[cfg(test)]
mod tests {
    use std::pin::Pin;
    use std::task::{Context, Poll};

    use kinhin_schema::Base64Json;
    use kinhin_schema::rpc::RpcMethod;
    use tokio::io::ReadBuf;

    use super::*;

    /// Gives one part per read, then breaks.
    struct Parts(Vec<&'static [u8]>);

    impl AsyncRead for Parts {
        fn poll_read(mut self: Pin<&mut Self>, _: &mut Context<'_>, buffer: &mut ReadBuf<'_>) -> Poll<io::Result<()>> {
            if self.0.is_empty() {
                return Poll::Ready(Err(io::ErrorKind::ConnectionReset.into()));
            }
            buffer.put_slice(self.0.remove(0));
            Poll::Ready(Ok(()))
        }
    }

    async fn read(parts: &[&'static [u8]], limit: usize) -> String {
        format!("{:?}", read_frame(&mut Parts(parts.to_vec()), limit).await)
    }

    /// `RPCWireTests.testEOFFlushesAnUnterminatedFrame`, `testOversizedRequestLineIsDropped`, and the rule of `readLine`
    /// that only a line break at the end of what came ends a request.
    #[tokio::test]
    async fn a_frame_ends_at_a_final_line_break_the_end_or_the_limit() {
        for (parts, limit, expected) in [
            (&[b"ab\n".as_slice()][..], 3, "Line([97, 98, 10])"),
            (&[b"a", b"b\n"], 3, "Line([97, 98, 10])"),
            (&[b"a\nb", b"\n"], 9, "Line([97, 10, 98, 10])"),
            (&[b"a", b""], 9, "Ended([97])"),
            (&[b""], 9, "Ended([])"),
            (&[b"abc\n"], 3, "TooLong"),
            (&[b"ab", b"cd"], 3, "TooLong"),
            (&[b"a"], 9, "Failed(Kind(ConnectionReset))"),
        ] {
            assert_eq!(read(parts, limit).await, expected, "{parts:?}");
        }
    }

    /// `RPCFramingTests.testResponseLineIsNewlineFramedJSON`, `RPCWireTests.testUnicodeSurvivesRequestAndResponseEncoding`;
    /// sorted keys, left-out fields and escaped slashes are section 2 of the protocol.
    #[test]
    fn lines_are_what_swift_writes() {
        let payload = || Some(Base64Json::from_document(vec![0xFF, 0xFF, 0xFF]));
        let request = RpcRequest {
            id: 7,
            method: RpcMethod::DeleteVm,
            payload: payload(),
            without_commands: None,
        };
        assert_eq!(
            String::from_utf8(request_line(request)).unwrap(),
            "{\"id\":7,\"method\":\"delete_vm\",\"payload\":\"\\/\\/\\/\\/\"}\n"
        );
        for (response, expected) in [
            (
                RpcResponse {
                    error: None,
                    id: 9,
                    ok: true,
                    payload: payload(),
                },
                "{\"id\":9,\"ok\":true,\"payload\":\"\\/\\/\\/\\/\"}\n",
            ),
            (
                RpcResponse {
                    error: Some("не найдено \"a/b\"\n🔥".to_owned()),
                    id: -1,
                    ok: false,
                    payload: None,
                },
                "{\"error\":\"не найдено \\\"a\\/b\\\"\\n🔥\",\"id\":-1,\"ok\":false}\n",
            ),
        ] {
            let line = response_line(response.clone());
            assert_eq!(String::from_utf8(line.clone()).unwrap(), expected);
            assert_eq!(serde_json::from_slice::<RpcResponse>(&line).unwrap(), response);
        }
    }

    #[test]
    fn a_description_never_quotes_what_was_sent() {
        let error = serde_json::from_str::<RpcRequest>(r#""ghp_example""#).unwrap_err();
        assert!(error.to_string().contains("ghp_example"), "serde_json quotes it");
        assert_eq!(describe(&error), "Data error at line 1 column 13");
    }
}
