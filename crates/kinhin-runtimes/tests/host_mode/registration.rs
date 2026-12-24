//! Registering, and what happens when that does not work.

use std::collections::BTreeMap;

use kinhin_domain::{RegistrationRequest, Runtime, RuntimeError, Secret};
use kinhin_runtimes::Error;
use kinhin_testkit::forge::FakeForge;
use tokio_util::sync::CancellationToken;

use crate::bench::{Bench, Line, PATIENCE, all_ended, id, provider, route};

/// The instance has no processes: otherwise one would be recorded.
fn nothing_started(bench: &Bench) -> bool {
    (1..=2).all(|number| {
        !bench
            .folder()
            .join(format!("gitea-{number}/kinhin-processes.json"))
            .exists()
    })
}

pub async fn a_failed_registration_starts_nothing() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    let mut registration = bench.runners(&["job", "job"]);
    registration.runners[1].register.push("fails".to_owned());
    let result = bench.register(registration).await.unwrap();
    assert_eq!((result.exit_code, result.stderr.as_str()), (3, "the forge says no\n"));
    assert!(nothing_started(&bench));
    for number in 1..=2 {
        assert!(!bench.folder().join(format!("gitea-{number}/.kinhin-token")).exists());
    }

    // A token that stays would be there for the jobs.
    let mut registration = bench.runners(&["job"]);
    registration.runners[0].register.push("keeps-token".to_owned());
    let error = bench.register(registration).await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("host: removing the registration token failed"),
        "{error}"
    );
    assert!(nothing_started(&bench));
    bench.teardown().await;
}

pub async fn a_cancelled_registration_stops() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    let (runtime, cancel) = (bench.runtime(), CancellationToken::new());
    bench.provision().await.unwrap();

    // While the agent registers.
    let mut registration = bench.runners(&["job"]);
    registration.runners[0]
        .register
        .extend(["hangs".to_owned(), line.address()]);
    let agent = tokio::task::spawn_blocking({
        let cancel = cancel.clone();
        move || {
            let agent = line.expect(&["registration"]);
            cancel.cancel();
            agent
        }
    });
    let text = registration.to_text();
    let cancelled = runtime.exec_registration(&id(), None, text, PATIENCE, &cancel).await;
    assert!(matches!(cancelled, Err(RuntimeError::Cancelled)));
    assert!(all_ended(agent.await.unwrap()));

    // Before the first one starts.
    let mut registration = bench.runners(&["job"]);
    registration.runners.clear();
    let text = registration.to_text();
    let nothing = runtime.exec_registration(&id(), None, text, PATIENCE, &cancel).await;
    assert_eq!(nothing.unwrap().stdout, "0 runner(s) started on the host\n");
    let cancelled = runtime.provision(&id(), &route(), &cancel).await;
    assert!(matches!(cancelled, Err(RuntimeError::Cancelled)));
    assert!(nothing_started(&bench));
    bench.teardown().await;
}

pub async fn it_comes_from_the_request() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let runtime = bench.runtime();
    let (gitea, github) = (FakeForge::gitea(), FakeForge::github());
    let (route, id) = (route(), id());
    let (token, none) = (Secret::new("GT".to_owned()), BTreeMap::new());
    let request = |forge| RegistrationRequest {
        forge,
        token: &token,
        runner_tokens: &none,
        instance: &id,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let text = runtime.registration_script(request(&gitea)).await.unwrap();
    assert!(text.expose().contains("https://gitea.example.com"), "{}", text.expose());
    assert!(runtime.registration_script(request(&github)).await.is_err());

    let never = CancellationToken::new();
    let script = Secret::new("echo hello".to_owned());
    let error = runtime
        .exec_registration(&id, None, script, PATIENCE, &never)
        .await
        .unwrap_err();
    assert!(matches!(provider(&error), Error::UnexpectedOutput { .. }), "{error}");
}
