//! Removing a runner from its server after its job, for an agent that does not do it. It belongs to the process that
//! looks after the runner, because kinhin may not run at that moment.

use std::time::Duration;

use kinhin_bootstrap::HostRemoval;
use reqwest::header::CONTENT_TYPE;
use reqwest::redirect::Policy;
use reqwest::{Client, StatusCode};
use tokio::runtime::Builder;
use tokio::time::sleep;

/// How often the server is asked, and how long in between. A server that does not answer all that time keeps the runner,
/// and the fleet takes the instance for a lost one.
const ATTEMPTS: u32 = 5;
const PAUSE: Duration = Duration::from_secs(1);
/// How long one question may take.
const TIMEOUT: Duration = Duration::from_secs(20);

/// Asks the server to remove the runner. Blocks.
pub(super) fn remove(removal: &HostRemoval) {
    // Without a runtime nobody can ask, which is as good as a server that does not answer.
    let _ = Builder::new_current_thread()
        .enable_all()
        .build()
        .map(|runtime| runtime.block_on(ask(removal)));
}

async fn ask(removal: &HostRemoval) {
    for _ in 0..ATTEMPTS {
        // Any other answer stays the same, such as the one for a runner that is gone already.
        if send(removal).await.is_ok_and(|status| !status.is_server_error()) {
            return;
        }
        sleep(PAUSE).await;
    }
}

async fn send(removal: &HostRemoval) -> Result<StatusCode, reqwest::Error> {
    // The token is in the body, and another server must not get it.
    let client = Client::builder().http1_only().redirect(Policy::none()).timeout(TIMEOUT);
    let built = client.build().and_then(|client| {
        let request = client.delete(&removal.url).header(CONTENT_TYPE, "application/json");
        let request = request.body(removal.body.clone()).build();
        request.map(|request| (client, request))
    });
    let (client, request) = built?;
    client.execute(request).await.map(|answer| answer.status())
}
