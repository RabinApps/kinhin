//! `OutsideRunnerRelayShellTests`, with the shell of this machine.

use std::sync::Mutex;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::Command;
use kinhin_domain::Secret;
use kinhin_outside::docker::ByteRunner;
use kinhin_outside::frame::Stream;
use kinhin_outside::step::StepOutput;
use kinhin_outside::unix::bytes::SystemBytes;
use tokio_util::sync::CancellationToken;

/// Cancels once something was printed.
#[derive(Default)]
struct Printed {
    pieces: Mutex<(Vec<u8>, Vec<u8>)>,
    cancel: Option<CancellationToken>,
}

#[async_trait]
impl StepOutput for Printed {
    async fn write(&self, stream: Stream, data: &[u8]) {
        let mut pieces = self.pieces.lock().unwrap();
        match stream {
            Stream::Stdout => pieces.0.extend(data),
            Stream::Stderr => pieces.1.extend(data),
        }
        if let Some(cancel) = &self.cancel {
            cancel.cancel();
        }
    }
}

fn script(text: &str) -> Command {
    Command {
        input: Some(Secret::new(text.as_bytes().to_vec())),
        environment: [("NAME".to_owned(), Secret::new("value".to_owned()))].into(),
        ..Command::new("/bin/sh", ["-s"])
    }
}

#[tokio::test]
async fn both_outputs_arrive_byte_for_byte() {
    let (printed, cancel) = (Printed::default(), CancellationToken::new());
    let command = script("printf '\\377\\000'; echo $NAME >&2; head -c 300000 /dev/zero; exit 9");
    assert_eq!(SystemBytes.stream(&command, &printed, &cancel).await.unwrap(), 9);
    let (out, errors) = printed.pieces.into_inner().unwrap();
    assert_eq!((out.len(), &out[..2]), (300_002, &[0xFF, 0][..]));
    assert_eq!(errors, b"value\n");
    // One that a signal ended has no status, and is no success.
    let printed = Printed::default();
    assert_eq!(
        SystemBytes
            .stream(&script("kill -9 $$"), &printed, &cancel)
            .await
            .unwrap(),
        1
    );
    let quiet = Command::new("/bin/sh", ["-c", "exit 0"]);
    assert_eq!(SystemBytes.stream(&quiet, &printed, &cancel).await.unwrap(), 0);
}

#[tokio::test]
async fn a_command_ends_when_nobody_waits_for_it() {
    let cancel = CancellationToken::new();
    let printed = Printed {
        cancel: Some(cancel.clone()),
        ..Printed::default()
    };
    let forever = script("echo started; exec sleep 1000");
    let stopped = SystemBytes.stream(&forever, &printed, &cancel).await.unwrap_err();
    assert_eq!(stopped.to_string(), "cancelled");
    let short = Command {
        timeout: Duration::from_millis(50),
        ..forever
    };
    let (printed, cancel) = (Printed::default(), CancellationToken::new());
    assert_eq!(SystemBytes.stream(&short, &printed, &cancel).await.unwrap(), 124);
    let missing = Command::new("/missing", [""; 0]);
    SystemBytes.stream(&missing, &printed, &cancel).await.unwrap_err();
}
