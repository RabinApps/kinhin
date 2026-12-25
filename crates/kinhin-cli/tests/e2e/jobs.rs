//! Long work on the machine, for a client of the socket.

use kinhin_daemon::{Client, Error};
use kinhin_schema::rpc::{JobStartReply, JobStatusReply, MachineJobState, RpcMethod, RpcResponse};
use rustix::process::Signal;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};

use crate::host::TestHost;

fn read<T: DeserializeOwned>(answer: RpcResponse) -> T {
    serde_json::from_slice(answer.payload.unwrap().document()).unwrap()
}

/// Starts `job`, or says why the daemon does not.
async fn start(client: &Client, job: Value) -> Result<String, String> {
    let answer = client.command_with(RpcMethod::JobStart, &job).await;
    answer.map(|answer| read::<JobStartReply>(answer).id).map_err(refusal)
}

fn refusal(error: Error) -> String {
    match error {
        Error::Rejected(why) => why,
        other => panic!("{other}"),
    }
}

async fn status(client: &Client, id: &str) -> JobStatusReply {
    let asked = json!({"id": id});
    read(client.command_with(RpcMethod::JobStatus, &asked).await.unwrap())
}

async fn end_of(host: &TestHost, client: &Client, id: &str) -> JobStatusReply {
    let has_ended = async || status(client, id).await.state != MachineJobState::Running;
    host.until("the job ends", has_ended).await;
    status(client, id).await
}

fn image() -> Value {
    json!({"kind": "prepare_image", "runtime": "docker"})
}

#[tokio::test(flavor = "multi_thread")]
async fn an_image_is_made_and_followed_over_the_socket() {
    let host = TestHost::new().await;
    let daemon = host.daemon(true).await;
    let client = host.client();
    let id = start(&client, image()).await.unwrap();
    let ended = end_of(&host, &client, &id).await;
    assert_eq!(
        (ended.state, ended.problem),
        (MachineJobState::Succeeded, None),
        "{:?}",
        ended.lines
    );
    let has = |text: &str| ended.lines.iter().any(|line| line.contains(text));
    assert!(
        has("step in kinhin-prepare-tmp-") && has("the image is ready"),
        "{:?}",
        ended.lines
    );

    // The `docker` of this host is there, so there is nothing to install.
    let id = start(&client, json!({"kind": "install", "runtime": "docker"}))
        .await
        .unwrap();
    let ended = end_of(&host, &client, &id).await;
    assert_eq!(ended.state, MachineJobState::Succeeded);
    assert_eq!(ended.lines, ["Docker is already installed"]);

    host.misbehave("is-full", true);
    let id = start(&client, image()).await.unwrap();
    let ended = end_of(&host, &client, &id).await;
    assert_eq!(ended.state, MachineJobState::Failed);
    assert!(ended.problem.unwrap().contains("no space left on device"));
    assert_eq!(host.containers(), Vec::<String>::new());

    let other = json!({"kind": "prepare_image", "runtime": "docker", "image": "other"});
    let error = start(&client, other).await.unwrap_err();
    assert_eq!(error, "the config has no image 'other' for docker");
    assert_eq!(daemon.end(Signal::TERM).await.0.code(), Some(0));
}

#[tokio::test(flavor = "multi_thread")]
async fn work_that_is_cancelled_leaves_nothing_behind() {
    let host = TestHost::new().await;
    host.misbehave("hangs", true);
    let daemon = host.daemon(true).await;
    let client = host.client();
    let id = start(&client, image()).await.unwrap();
    let is_at_work = async || !status(&client, &id).await.lines.is_empty() && !host.containers().is_empty();
    host.until("it is at work", is_at_work).await;
    assert_eq!(host.fleet().await["machineJob"], "prepare_image");
    let error = start(&client, image()).await.unwrap_err();
    assert!(error.contains("already busy with 'making an image'"), "{error}");
    client
        .command_with(RpcMethod::JobCancel, &json!({"id": id}))
        .await
        .unwrap();
    assert_eq!(end_of(&host, &client, &id).await.state, MachineJobState::Cancelled);
    assert_eq!(host.containers(), Vec::<String>::new());

    // So does work that the end of the daemon cuts short.
    start(&client, image()).await.unwrap();
    host.until("it is at work again", async || !host.containers().is_empty())
        .await;
    assert_eq!(daemon.end(Signal::TERM).await.0.code(), Some(0));
    assert_eq!(host.containers(), Vec::<String>::new());

    // Another daemon knows nothing of it.
    host.misbehave("hangs", false);
    let next = host.daemon(true).await;
    let error = client
        .command_with(RpcMethod::JobStatus, &json!({"id": id}))
        .await
        .unwrap_err();
    assert_eq!(refusal(error), format!("no job matches '{id}'"));
    assert!(
        client
            .command(RpcMethod::JobStatus, None)
            .await
            .unwrap()
            .payload
            .is_none()
    );
    assert_eq!(next.end(Signal::TERM).await.0.code(), Some(0));
}
