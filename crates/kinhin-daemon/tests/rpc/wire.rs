//! What goes over the connection: `RPCWireTests`, `RPCHostileServerTests` and `Tests/Contract/transport.test.mjs`.

use std::time::Duration;

use kinhin_schema::rpc::RpcMethod;
use tokio::io::{AsyncReadExt, AsyncWriteExt};

use crate::support::{Daemon, lines, read_all};

const UNDECODABLE: &str = "{\"error\":\"undecodable request\",\"id\":-1,\"ok\":false}\n";

/// `testFastHandlerAnswersAndCancelsTheTimeout`, `testNullPayloadDecodesAsNil`,
/// `RPCDaemonDispatchTests.testDaemonEchoesRequestIDOnEveryResponse` and the contract suite's "unknown request fields are
/// ignored".
#[tokio::test]
async fn a_request_gets_one_line_and_the_connection_closes() {
    let daemon = Daemon::start();
    for (request, answer) in [
        ("{\"id\":8,\"method\":\"pause\"}\n", "{\"id\":8,\"ok\":true}\n"),
        (
            "{\"id\":5,\"method\":\"pause\",\"payload\":null}\r\n",
            "{\"id\":5,\"ok\":true}\n",
        ),
        (
            "{\"id\":7,\"method\":\"pause\",\"extra\":[{}],\"payload\":\"WzFd\"}\n",
            "{\"id\":7,\"ok\":true}\n",
        ),
        (
            "{\"id\":-3,\"method\":\"delete_vm\"}\n",
            "{\"error\":\"expected {\\\"id\\\": \\\"...\\\"}\",\"id\":-3,\"ok\":false}\n",
        ),
    ] {
        assert_eq!(daemon.exchange(request.as_bytes()).await, answer, "{request}");
    }
}

/// `testGarbageRequestGetsUndecodableErrorResponse`, `testValidJSONWithWrongShapeGetsUndecodableErrorResponse`,
/// `testUnknownMethodDoesNotDecode`, `testHostilePayloadsGetAnErrorReplyOrACleanDropAndNeverHurtTheServer` and the
/// undecodable cases of the contract suite.
#[tokio::test]
async fn garbage_is_undecodable_and_does_not_hurt_the_server() {
    let daemon = Daemon::start();
    let nested = "[".repeat(100_000) + "\n";
    let nested_objects = "{\"a\":".repeat(50_000) + "\n";
    for request in [
        b"this is not json {{{\n".as_slice(),
        b"[1, 2, 3]\n",
        b"\n",
        b"{\"id\":1,\"method\":\"teleport_vm\"}\n",
        b"{\"method\":\"ping\"}\n",
        b"{\"id\":1}\n",
        b"{\"id\":\"1\",\"method\":\"ping\"}\n",
        b"{\"id\":1,\"method\":\"status\",\"payload\":{\"includeUsage\":false}}\n",
        b"{\"id\":1,\"method\":\"status\",\"payload\":\"%%%\"}\n",
        b"{\"id\":1,\"method\":\"ping\"}\n{\"id\":2,\"method\":\"ping\"}\n",
        nested.as_bytes(),
        nested_objects.as_bytes(),
        b"{\"id\":1e999999999999,\"method\":\"ping\"}\n",
        b"{\"id\":99999999999999999999999999,\"method\":\"ping\"}\n",
        &[0xFF, 0xFE, 0xC0, 0x80, 0xED, 0xA0, 0x80, b'\n'],
        &[&[0; 64][..], b"\n"].concat(),
        b"{\"id\":1,\0\"method\":\"ping\"}\n",
    ] {
        let start = String::from_utf8_lossy(&request[..request.len().min(60)]);
        assert_eq!(daemon.exchange(request).await, UNDECODABLE, "{start}");
        assert!(daemon.is_alive().await, "{start}");
    }
    assert_eq!(daemon.engine.calls(), [], "none of it reached the engine");
}

/// Swift logs the decoder's error, which describes the value; `serde_json`'s would quote it.
#[tokio::test]
async fn a_token_in_a_malformed_request_is_never_logged() {
    let daemon = Daemon::start();
    daemon.exchange(b"\"my-very-own-token\"\n").await;
    // The payload is the text "my-very-own-token" where an object belongs.
    let answer = daemon
        .exchange(b"{\"id\":1,\"method\":\"replace_token\",\"payload\":\"Im15LXZlcnktb3duLXRva2VuIg==\"}\n")
        .await;
    assert!(answer.contains("expected {\\\"pat\\\""), "{answer}");
    assert_eq!(
        lines(&daemon.log),
        [
            "undecodable request: Data error at line 1 column 19",
            "rejected malformed replace_token payload: Data error at line 1 column 19",
        ]
    );
}

/// `testEOFFlushesAnUnterminatedFrame`, `testEmptyConnectionClosesWithoutResponse`.
#[tokio::test]
async fn closing_the_sending_side_ends_a_request() {
    let daemon = Daemon::start();
    for (request, answer) in [
        ("{\"id\":3,\"method\":\"pause\"}", "{\"id\":3,\"ok\":true}\n"),
        ("{\"id\":3,\"method\":\"pau", UNDECODABLE),
        ("", ""),
    ] {
        let mut stream = daemon.memory.open().await;
        stream.write_all(request.as_bytes()).await.unwrap();
        stream.shutdown().await.unwrap();
        assert_eq!(read_all(&mut stream).await, answer, "{request}");
    }
}

/// `testOversizedRequestLineIsDropped`, `testOversizeCapAcceptsLargeButLegalLines`.
#[tokio::test]
async fn a_request_may_have_a_million_bytes() {
    let daemon = Daemon::start();
    let sized = |bytes: usize| {
        let (start, end) = ("{\"id\":2,\"method\":\"pause\",\"pad\":\"", "\"}\n");
        format!("{start}{}{end}", "x".repeat(bytes - start.len() - end.len()))
    };
    assert_eq!(
        daemon.exchange(sized(1_000_000).as_bytes()).await,
        "{\"id\":2,\"ok\":true}\n"
    );
    assert_eq!(daemon.exchange(sized(1_000_001).as_bytes()).await, "");
    assert_eq!(
        daemon.exchange(&vec![b' '; 1_500_000]).await,
        "",
        "no line break at all"
    );
    assert_eq!(daemon.engine.calls().len(), 1);
    assert!(daemon.is_alive().await);
}

/// `RPCHostileClientTests.testALargeLegitimateResponseStillArrives`.
#[tokio::test]
async fn a_large_answer_arrives_whole() {
    let daemon = Daemon::start();
    let text = "/é".repeat(1_500_000);
    daemon
        .engine
        .answer(kinhin_daemon::Call::HealingStatus, text.clone().into());
    let response = daemon.call(RpcMethod::HealingStatus, None).await.unwrap();
    let payload: String = serde_json::from_slice(response.payload.unwrap().document()).unwrap();
    assert_eq!(payload.len(), text.len());
    assert!(payload.chars().eq(text.chars()));
}

/// In Swift such a client keeps its slot, and the thread that writes, for ever.
#[tokio::test(start_paused = true)]
async fn a_client_that_does_not_read_its_answer_is_dropped_after_a_minute() {
    let daemon = Daemon::start();
    daemon
        .engine
        .answer(kinhin_daemon::Call::HealingStatus, "x".repeat(200_000).into());
    let mut stream = daemon.memory.open().await;
    let start = tokio::time::Instant::now();
    stream
        .write_all(b"{\"id\":1,\"method\":\"healing_status\"}\n")
        .await
        .unwrap();
    while lines(&daemon.log).is_empty() {
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert_eq!(start.elapsed().as_secs(), 60);
    assert_eq!(
        lines(&daemon.log),
        ["could not write response: the client does not read it"]
    );
    let mut rest = Vec::new();
    stream.read_to_end(&mut rest).await.unwrap();
    assert_eq!(rest.len(), crate::support::PIPE_BYTES, "cut off");
}
