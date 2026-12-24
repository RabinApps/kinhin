//! What Windows says as long as it has no transport.

use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_daemon::{Client, Error, bind};

#[tokio::test]
async fn windows_says_that_there_is_no_transport_yet() {
    let path = Path::new("daemon.sock");
    let error = bind(Arc::new(SystemOs), path).await.err().unwrap();
    assert!(matches!(error, Error::NoTransport));
    assert_eq!(error.to_string(), "the daemon's RPC is not available on Windows yet");
    assert!(matches!(Client::new(path).ping().await, Err(Error::NoTransport)));
}
