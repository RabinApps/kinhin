//! The way from a support directory to its daemon, with this system's own transport.

use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_daemon::{Doorway, Server, SocketDoorway, Stopped};
use tokio_util::sync::CancellationToken;

use crate::support::{Engine, quiet_log};

#[tokio::test]
async fn the_client_of_a_support_directory_reaches_its_daemon() {
    let folder = tempfile::tempdir().unwrap();
    let surroundings = Surroundings {
        support_directory: Some(folder.path().into()),
        ..Surroundings::default()
    };
    let doorway = SocketDoorway::new(Arc::new(SystemOs), &Paths::new(Platform::CURRENT, &surroundings));
    let client = doorway.client();
    assert!(!client.is_alive().await);
    let listener = doorway.open().await.unwrap();
    let stop = CancellationToken::new();
    let server = Server::new(Arc::new(Engine::default()), quiet_log(), "1.2.3");
    let serving = tokio::spawn(server.serve(listener, stop.clone()));
    assert!(client.is_alive().await);
    stop.cancel();
    assert_eq!(serving.await.unwrap(), Stopped::Finished);
}
