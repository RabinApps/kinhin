//! A runner that does not remove itself from its server. The one of GitLab, whose job is over at once here.

use std::collections::BTreeMap;
use std::time::{Duration, Instant};

use kinhin_bootstrap::HostRegistration;
use kinhin_domain::{InstanceState, RegistrationRequest, Runtime, Secret};
use kinhin_testkit::forge::FakeForge;
use tokio::time::sleep;
use wiremock::matchers::{body_string, header, method, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::bench::{Bench, PATIENCE, id, route};

/// Starts a runner that is to be removed at `address`, and waits until all of the instance has ended.
async fn run(address: &str) {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.install("gitlab-runner");
    let (runtime, forge, route, id) = (bench.runtime(), FakeForge::gitlab(), route(), id());
    let tokens = BTreeMap::from([("kinhin-1".to_owned(), Secret::new("glrt-1".to_owned()))]);
    let token = Secret::new(String::new());
    let request = RegistrationRequest {
        forge: &forge,
        token: &token,
        runner_tokens: &tokens,
        instance: &id,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let text = runtime.registration_script(request).await.unwrap();
    let mut registration = HostRegistration::from_text(&text).unwrap();
    let removal = registration.runners[0].removal.as_mut().unwrap();
    assert!(removal.url.ends_with("/api/v4/runners"), "{}", removal.url);
    removal.url = format!("{address}/api/v4/runners");
    bench.provision().await.unwrap();
    let result = bench.register(registration).await.unwrap();
    assert!(result.succeeded(), "{result:?}");
    let limit = Instant::now() + PATIENCE;
    while runtime.state(&id).await.unwrap() != InstanceState::Stopped {
        assert!(Instant::now() < limit, "it still runs");
        sleep(Duration::from_millis(20)).await;
    }
    bench.teardown().await;
}

pub async fn a_runner_is_removed_after_its_job() {
    let server = MockServer::start().await;
    let asked = || {
        let asked = Mock::given(method("DELETE")).and(path("/api/v4/runners"));
        let asked = asked.and(header("content-type", "application/json"));
        asked.and(body_string(r#"{"token":"glrt-1"}"#))
    };
    // A server that has trouble is asked again.
    let trouble = asked().respond_with(ResponseTemplate::new(502)).up_to_n_times(1);
    trouble.expect(1).mount(&server).await;
    asked()
        .respond_with(ResponseTemplate::new(204))
        .expect(1)
        .mount(&server)
        .await;
    run(&server.uri()).await;
    server.verify().await;
}

pub async fn a_server_that_does_not_answer_keeps_the_runner() {
    // Nothing listens on port 1, and the other one is no address.
    for address in ["http://127.0.0.1:1", "no address"] {
        run(address).await;
    }
}
