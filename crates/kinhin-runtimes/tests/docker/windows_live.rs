//! Windows containers of the Docker on this machine. They need a Windows host with a hypervisor, whose Docker runs Windows
//! containers, and download an image of several GB:
//!
//! ```text
//! cargo test -p kinhin-runtimes --test docker -- --ignored windows_live
//! ```

use std::collections::BTreeMap;
use std::env;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{
    DockerPlatform, Forge as _, ForgeId, HostOs, InstanceId, InstanceState, IsolationMode, RegistrationRequest,
    RepoRoute, Runtime, RuntimeError, Secret, ShellResult,
};
use kinhin_runtimes::{DockerRuntime, DockerSettings, Host, system_interfaces};
use kinhin_testkit::forge::FakeForge;
use tokio_util::sync::CancellationToken;

use crate::live::{naming, new_ids};
use crate::{route, services};

/// Another version of Windows than most hosts have, which only runs with Hyper-V isolation there.
const IMAGE: &str = "mcr.microsoft.com/windows/servercore:ltsc2022";

fn runtime() -> DockerRuntime {
    let settings = DockerSettings::new(
        env::var("KINHIN_WINDOWS_IMAGE").unwrap_or_else(|_| IMAGE.to_owned()),
        DockerPlatform::WindowsAmd64,
    );
    let host = Host {
        os: HostOs::Windows,
        home: env::home_dir().unwrap_or_default(),
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let runner = Arc::new(SystemRunner::new(Reach::Process));
    DockerRuntime::new(settings, naming(), host, services(runner))
}

/// A container with GitHub's real runner, whose token is wrong: everything works but the registration.
async fn use_container(runtime: &DockerRuntime, id: &InstanceId, route: &RepoRoute) -> Result<(), RuntimeError> {
    let (cancel, minutes) = (CancellationToken::new(), Duration::from_mins(10));
    let run = async |script: String| -> Result<ShellResult, RuntimeError> {
        let script = Secret::new(script);
        runtime.exec_registration(id, None, script, minutes, &cancel).await
    };
    runtime.provision(id, route, &cancel).await?;
    runtime.await_ready(id, minutes, &cancel).await?;
    assert_eq!(runtime.state(id).await?, InstanceState::Running);

    let result = run("[Console]::Out.Write('kinhin'); exit 3".to_owned()).await?;
    assert_eq!((result.exit_code, &*result.stdout), (3, "kinhin"), "{result:?}");

    let request = RegistrationRequest {
        forge: &FakeForge::github(),
        token: &Secret::new("not-a-token".to_owned()),
        runner_tokens: &BTreeMap::new(),
        instance: id,
        runner_count: 1,
        route,
        labels: None,
    };
    let script = runtime.registration_script(request).await?;
    let result = run(script.expose().clone()).await?;
    println!("{result:?}");
    let said = format!("{}{}", result.stdout, result.stderr);
    assert!(!result.succeeded() && said.contains("could not register"), "{said}");
    // It had all its settings and asked the server.
    assert!(said.contains("Http response code"), "{said}");

    // A program that goes on does not keep `docker exec` from ending, as the runner must not.
    let detached =
        "Start-Process cmd.exe -ArgumentList '/c ping -n 600 127.0.0.1 > NUL' -WindowStyle Hidden; 'started'";
    let began = std::time::Instant::now();
    let result = run(detached.to_owned()).await?;
    assert!(
        result.succeeded() && began.elapsed() < Duration::from_mins(2),
        "{result:?}"
    );
    let still = run("@(Get-Process ping).Count".to_owned()).await?;
    assert_eq!(still.stdout.trim(), "1", "{still:?}");
    Ok(())
}

/// The real runner of `forge`, downloaded from its publisher and checked. It starts, and its server refuses the wrong token.
async fn use_runner(runtime: &DockerRuntime, id: &InstanceId, forge: &FakeForge, program: &str) {
    let (cancel, minutes) = (CancellationToken::new(), Duration::from_mins(10));
    let run = async |script: String| {
        let ran = runtime.exec_registration(id, None, Secret::new(script), minutes, &cancel);
        let result = ran.await.unwrap();
        println!("{}: {result:?}", forge.credentials().forge.as_str());
        result
    };
    let route = route(IsolationMode::Shared);
    let request = RegistrationRequest {
        forge,
        token: &Secret::new("not-a-token".to_owned()),
        runner_tokens: &BTreeMap::from([(id.to_string(), Secret::new("not-a-token".to_owned()))]),
        instance: id,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let script = runtime.registration_script(request).await.unwrap();
    let registered = run(script.expose().clone()).await;
    // GitLab's runner was registered by its forge, and goes on asking.
    let goes_on = forge.credentials().forge == ForgeId::GitLab;
    assert_eq!(registered.succeeded(), goes_on, "{registered:?}");
    let said = format!("{}{}", registered.stdout, registered.stderr);
    assert!(!said.contains("SHA-256"), "{said}");
    let shown = run(format!("& {program} --version")).await;
    assert!(shown.succeeded(), "{shown:?}");
}

#[tokio::test]
#[ignore = "needs a Docker with Windows containers and a hypervisor"]
async fn the_runners_of_the_other_forges_run_in_a_windows_container() {
    let runtime = runtime();
    let [_, id] = new_ids();
    let (cancel, minutes) = (CancellationToken::new(), Duration::from_mins(10));
    let shared = route(IsolationMode::Shared);
    runtime.provision(&id, &shared, &cancel).await.unwrap();
    runtime.await_ready(&id, minutes, &cancel).await.unwrap();
    for (forge, program) in [
        (FakeForge::gitea(), r"C:\gitea-runner\gitea-runner.exe"),
        (FakeForge::gitlab(), r"C:\gitlab-runner\gitlab-runner.exe"),
        (FakeForge::buildkite(), r"C:\buildkite-agent\buildkite-agent.exe"),
        (FakeForge::azure_devops(), r"C:\azure-agent\bin\Agent.Listener.exe"),
    ] {
        use_runner(&runtime, &id, &forge, program).await;
    }
    runtime.teardown(&id).await.unwrap();
}

#[tokio::test]
#[ignore = "needs a Docker with Windows containers and a hypervisor"]
async fn a_windows_container_lives_and_its_runner_asks_github() {
    let runtime = runtime();
    let health = runtime.health().await;
    assert!(health.is_ready(), "{health:?}");
    let [id, _] = new_ids();
    let used = use_container(&runtime, &id, &route(IsolationMode::Shared)).await;
    let removed = runtime.teardown(&id).await;
    used.unwrap();
    removed.unwrap();
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Gone);
}
