//! Registering, and what happens when that does not work.

use std::collections::BTreeMap;
use std::fs;
use std::time::Duration;

use kinhin_bootstrap::{HostRefusal, HostRegistration};
use kinhin_domain::{InstanceState, RegistrationRequest, Runtime, RuntimeError, Secret};
use kinhin_runtimes::{Error, HostAgent};
use kinhin_testkit::forge::FakeForge;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::bench::{Bench, Line, PATIENCE, all_ended, id, provider, register_with, route};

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
    registration.runners.swap(0, 1);
    register_with(&mut registration, &["fails"]);
    registration.runners.swap(0, 1);
    let result = bench.register(registration).await.unwrap();
    assert_eq!((result.exit_code, result.stderr.as_str()), (3, "the forge says no\n"));
    assert!(nothing_started(&bench));
    for number in 1..=2 {
        assert!(!bench.folder().join(format!("gitea-{number}/.kinhin-token")).exists());
    }

    // A token that stays would be there for the jobs.
    let mut registration = bench.runners(&["job"]);
    register_with(&mut registration, &["keeps-token"]);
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

/// The agent registers all the same, and only says that the runner is not what was asked for.
pub async fn a_registration_that_is_not_what_was_asked_for_starts_nothing() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    let mut registration = bench.runners(&["job"]);
    registration.runners[0].refusal = Some(HostRefusal {
        said: "not for one job".to_owned(),
        why: "the server is too old".to_owned(),
    });
    register_with(&mut registration, &["says", "this one is not for one job, upgrade"]);
    let result = bench.register(registration.clone()).await.unwrap();
    assert_eq!((result.exit_code, result.stderr.as_str()), (1, "the server is too old"));
    assert!(nothing_started(&bench));

    // What went wrong itself says more.
    let register = registration.runners[0].register.as_mut().unwrap();
    register.arguments.truncate(3);
    register.arguments.push("fails".to_owned());
    registration.runners[0].refusal = Some(HostRefusal {
        said: "the forge says no".to_owned(),
        why: "the server is too old".to_owned(),
    });
    let result = bench.register(registration).await.unwrap();
    assert_eq!((result.exit_code, result.stderr.as_str()), (3, "the forge says no\n"));
    bench.teardown().await;
}

pub async fn a_cancelled_registration_stops() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    let (runtime, cancel) = (bench.runtime(), CancellationToken::new());
    bench.provision().await.unwrap();

    // While the agent registers.
    let mut registration = bench.runners(&["job"]);
    register_with(&mut registration, &["hangs", &line.address()]);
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
    // The agent of Gitea is of no use to GitHub or GitLab.
    let error = runtime.registration_script(request(&github)).await.unwrap_err();
    assert!(matches!(provider(&error), Error::HostAgentMissing(path) if path.starts_with(bench.agents())));
    assert!(
        runtime
            .registration_script(request(&FakeForge::gitlab()))
            .await
            .is_err()
    );

    let never = CancellationToken::new();
    let script = Secret::new("echo hello".to_owned());
    let error = runtime
        .exec_registration(&id, None, script, PATIENCE, &never)
        .await
        .unwrap_err();
    assert!(matches!(provider(&error), Error::UnexpectedOutput { .. }), "{error}");
}

/// GitHub's runner keeps its registration beside its program, so each one gets a copy of the agent.
pub async fn each_github_runner_has_its_own_agent() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    let template = bench.install_github();
    let (runtime, forge) = (bench.runtime(), FakeForge::github());
    let (route, id, token, none) = (route(), id(), Secret::new("RT".to_owned()), BTreeMap::new());
    let labels = ["kinhin-host".to_owned()];
    let request = RegistrationRequest {
        forge: &forge,
        token: &token,
        runner_tokens: &none,
        instance: &id,
        runner_count: 2,
        route: &route,
        labels: Some(&labels),
    };
    let text = runtime.registration_script(request).await.unwrap();
    let mut registration = HostRegistration::from_text(&text).unwrap();
    for runner in &mut registration.runners {
        let arguments = &mut runner.register.as_mut().unwrap().arguments;
        assert_eq!(arguments[2], "https://github.com/acme/widgets");
        arguments[2] = line.address();
    }
    bench.provision().await.unwrap();
    let result = bench.register(registration.clone()).await.unwrap();
    assert!(result.succeeded(), "{result:?}");
    let programs = line.expect(&["kinhin-1-r1", "kinhin-1-r2"]);
    assert!(!template.join(".runner").exists());
    for number in 1..=2 {
        assert!(bench.folder().join(format!("github-{number}/.runner")).exists());
    }
    bench.teardown().await;
    assert!(all_ended(programs));

    // One that a scale set made has nothing to register.
    registration.runners.truncate(1);
    let runner = &mut registration.runners[0];
    runner.register = None;
    let config = (
        "ACTIONS_RUNNER_INPUT_JITCONFIG".to_owned(),
        format!("{} made", line.address()),
    );
    runner.run.environment.extend([config]);
    bench.provision().await.unwrap();
    assert!(bench.register(registration.clone()).await.unwrap().succeeded());
    let programs = line.expect(&["made"]);
    assert!(!bench.folder().join("github-1/.runner").exists());
    bench.teardown().await;
    assert!(all_ended(programs));

    // An agent that is gone meanwhile.
    fs::remove_dir_all(template).unwrap();
    bench.provision().await.unwrap();
    let error = bench.register(registration).await.unwrap_err().to_string();
    assert!(error.starts_with("host: preparing a runner failed"), "{error}");
    bench.teardown().await;
}

/// Every runner uses the program and the JDK that were installed once.
pub async fn the_runner_of_bitbucket_is_on_macos_and_linux() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let (runtime, forge) = (bench.runtime(), FakeForge::bitbucket());
    let (route, id, token) = (route(), id(), Secret::new(String::new()));
    let bundle = Secret::new("{w}|{r}|{u}|client|secret".to_owned());
    let bundles = BTreeMap::from([("kinhin-1".to_owned(), bundle)]);
    let request = || RegistrationRequest {
        forge: &forge,
        token: &token,
        runner_tokens: &bundles,
        instance: &id,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let refused = runtime.registration_script(request()).await.unwrap_err();
    if cfg!(windows) {
        assert!(refused.to_string().contains("no checksum"), "{refused}");
        return;
    }
    assert!(matches!(provider(&refused), Error::HostAgentMissing(_)), "{refused}");
    bench.install(&format!(
        "bitbucket-runner/{}",
        HostAgent::Bitbucket.program(kinhin_core::host::OS)
    ));
    let text = runtime.registration_script(request()).await.unwrap();
    let registration = HostRegistration::from_text(&text).unwrap();
    let jar = registration.runners[0].run.arguments.last().unwrap();
    assert_eq!(
        *jar,
        bench
            .agents()
            .join("bitbucket-runner/bin/runner.jar")
            .display()
            .to_string()
    );
}

pub async fn a_runner_gets_its_input_and_time_to_show_that_it_runs() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let mut bench = Bench::on(disk.path(), line.address());
    bench.provision().await.unwrap();
    let settling = |bench: &Bench, manner: &str| {
        let mut registration = bench.runners(&[manner]);
        registration.runners[0].settles = true;
        registration
    };
    let error = bench.register(settling(&bench, "fails")).await.unwrap_err().to_string();
    assert!(
        error.starts_with("host: starting a runner failed: the runner ended at once (exit ")
            && error.ends_with(": 4): ready for jobs no such account bye"),
        "{error}"
    );
    // One that had a job in this time has done its work.
    let result = bench.register(settling(&bench, "is-done")).await.unwrap();
    assert!(result.succeeded(), "{result:?}");

    bench.settings.settle = Duration::from_millis(200);
    let mut registration = settling(&bench, "reads");
    registration.runners[0].input = Some("a secret".to_owned());
    assert!(bench.register(registration).await.unwrap().succeeded());
    // The runner ends with its second connection, and what looks after it a moment later, by itself.
    drop(line.expect(&["a secret"]));
    drop(line.expect(&["agent"]));
    while bench.runtime().state(&id()).await.unwrap() == InstanceState::Running {
        sleep(Duration::from_millis(20)).await;
    }
    bench.teardown().await;
}
