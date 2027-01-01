//! An instance from `docker run` to `docker rm`.

use std::collections::BTreeMap;
use std::slice::from_ref;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{
    HostOs, InstanceState, IsolationMode, RepoRoute, Runtime, RuntimeError, RuntimeId, Secret, ShellResult,
};
use kinhin_runtimes::Error;
use kinhin_testkit::runtime::conformance::{OUTPUT_SCRIPT, Subject, check_lifecycle, check_unreachable};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, failure, ok};
use crate::{Bench, id, provider, route, sized};

const DAEMON_DOWN: &str = "Cannot connect to the Docker daemon at unix:///var/run/docker.sock.";
const HOSTS: [HostOs; 3] = [HostOs::MacOs, HostOs::Linux, HostOs::Windows];

#[tokio::test(start_paused = true)]
async fn it_passes_the_conformance_suite_on_every_host() {
    for os in HOSTS {
        let bench = Bench::new(os);
        let route = route(IsolationMode::Shared);
        let ids = [&id("kinhin-a"), &id("kinhin-b")];
        let subject = Subject {
            runtime: &bench.runtime(),
            route: &route,
            ids,
        };
        check_lifecycle(&subject).await.unwrap();
        assert_eq!(bench.docker.containers(), [""; 0]);
    }
}

#[tokio::test(start_paused = true)]
async fn it_never_mistakes_an_unreachable_docker_for_an_empty_one() {
    let (down, missing, uninstalled) = (Bench::new(HostOs::Linux), Bench::new(HostOs::MacOs), {
        let mut bench = Bench::new(HostOs::Windows);
        bench.settings.binary = Some(bench.disk.path().join("nothing-here"));
        bench
    });
    down.docker.always("", failure(DAEMON_DOWN));
    missing.docker.next("", (0..20).map(|_| Answer::Missing));
    for bench in [&down, &missing, &uninstalled] {
        let ids = [&id("kinhin-a"), &id("kinhin-b")];
        let subject = Subject {
            runtime: &bench.runtime(),
            route: &route(IsolationMode::Shared),
            ids,
        };
        check_unreachable(&subject).await.unwrap();
    }

    let message = |error: RuntimeError| {
        provider(&error);
        error.to_string()
    };
    assert_eq!(
        message(down.runtime().existing_instance_ids().await.unwrap_err()),
        format!("docker: listing containers failed: {DAEMON_DOWN}")
    );
    let launch = missing.runtime().existing_instance_ids().await.unwrap_err();
    assert!(message(launch).starts_with("Failed to launch process: "));
    assert_eq!(
        message(uninstalled.runtime().existing_instance_ids().await.unwrap_err()),
        "Docker is not installed (docker was not found)."
    );
}

// DockerRuntimeTests.testProvisionRunsDetachedWithResourceLimits. The arguments themselves are tested beside the code.
#[tokio::test]
async fn a_new_instance_is_looked_for_and_then_run() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    assert_eq!(runtime.id(), RuntimeId::Docker);
    let cancel = CancellationToken::new();
    runtime
        .provision(&id("kinhin-abc"), &route(IsolationMode::Shared), &cancel)
        .await
        .unwrap();
    let calls = bench.docker.calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(calls[0].arguments, ["ps", "--all", "--format", "{{.Names}}"]);
    assert!(calls[1].line().starts_with("run --detach --name kinhin-abc --cpus 2 "));
    let binary = bench.settings.binary.as_ref().unwrap().display().to_string();
    assert!(
        calls
            .iter()
            .all(|call| call.program == binary && call.timeout == Duration::from_mins(2))
    );
    assert_eq!(
        bench.logged(),
        ["kinhin-abc: starting Linux container from img (2 vCPU, 4 GB, linux/arm64)"]
    );
}

// DockerRuntimeTests.testProvisionIsIdempotentForExistingContainer, DockerLifecycleTests.testExistingContainerIsStartedNotReRun
#[tokio::test]
async fn an_instance_that_exists_is_started_and_not_run_again() {
    let bench = Bench::new(HostOs::Linux);
    bench.docker.put_container("kinhin-abc", false);
    let runtime = bench.runtime();
    // An instance another engine made keeps the cache it was made with.
    let route = RepoRoute {
        cache_mount: true,
        ..route(IsolationMode::Shared)
    };
    let (id, cancel) = (id("kinhin-abc"), CancellationToken::new());
    runtime.provision(&id, &route, &cancel).await.unwrap();
    assert_eq!(bench.docker.calls()[1].arguments, ["start", "kinhin-abc"]);
    assert_eq!(bench.docker.calls().len(), 2);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Running);

    bench.docker.always(
        "start",
        failure("Error response from daemon: port is already allocated"),
    );
    let error = runtime.provision(&id, &route, &cancel).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "docker: starting container kinhin-abc failed: Error response from daemon: port is already allocated"
    );
}

#[tokio::test]
async fn a_failed_start_says_what_docker_said_without_its_secrets() {
    let conflict = "docker: Error response from daemon: Conflict. The container name \"/kinhin-abc\" is already in use";
    for (result, detail) in [
        (failure(conflict), conflict),
        (
            failure("Unable to find image 'img:latest' locally\ndocker: pull access denied for img"),
            "Unable to find image 'img:latest' locally\ndocker: pull access denied for img",
        ),
        (failure("denied: supersecretvalue"), "denied: [REDACTED]"),
        (
            ShellResult {
                exit_code: 125,
                ..ShellResult::default()
            },
            "no error output (exit 125)",
        ),
    ] {
        let bench = Bench::new(HostOs::Linux);
        bench.services.redactor.register_secret("supersecretvalue");
        bench.docker.always("run", result);
        let route = route(IsolationMode::Shared);
        let (runtime, cancel) = (bench.runtime(), CancellationToken::new());
        let error = runtime.provision(&id("kinhin-abc"), &route, &cancel).await.unwrap_err();
        assert!(matches!(provider(&error), Error::CommandFailed { .. }));
        assert_eq!(
            error.to_string(),
            format!("docker: starting a container from img failed: {detail}")
        );
    }
}

#[tokio::test]
async fn what_this_version_cannot_do_is_refused_before_anything_runs() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let cancel = CancellationToken::new();
    let outside = RepoRoute {
        outside_runner: true,
        ..route(IsolationMode::Strict)
    };
    let error = runtime.provision(&id("kinhin-a"), &outside, &cancel).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "kinhin-a keeps its runner outside the VM: kinhin runs strict Bitbucket steps in Docker containers only once that \
         has passed a live run against Bitbucket"
    );
    assert!(matches!(provider(&error), Error::OutsideRunner { .. }));
    assert_eq!(bench.docker.calls().len(), 0);

    for mode in [IsolationMode::Shared, IsolationMode::Off] {
        let cached = RepoRoute {
            cache_mount: true,
            ..route(mode)
        };
        let error = runtime.provision(&id("kinhin-a"), &cached, &cancel).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            "kinhin-a was not started: share_cache is on, and this version cannot mount the toolchain cache. \
             Turn share_cache off for this project"
        );
    }
    assert_eq!(bench.docker.verbs(), ["ps", "ps"]);
}

// DockerRuntimeTests.testAwaitReadyPollsUntilContainerAppears
#[tokio::test(start_paused = true)]
async fn waiting_asks_once_a_second_until_the_container_runs() {
    let bench = Bench::new(HostOs::Linux);
    bench.docker.put_container("kinhin-abc", true);
    let answers = [ok(""), ok("other\n")].map(Answer::Result);
    bench.docker.next("ps", answers);
    let started = Instant::now();
    let runtime = bench.runtime();
    let (id, cancel) = (id("kinhin-abc"), CancellationToken::new());
    let address = runtime.await_ready(&id, Duration::from_secs(10), &cancel);
    assert_eq!(address.await.unwrap(), None, "no address to dial");
    assert_eq!(started.elapsed(), Duration::from_secs(2));
    let lines: Vec<_> = bench.docker.calls().iter().map(crate::fake::Call::line).collect();
    assert_eq!(lines, ["ps --format {{.Names}}"; 3]);
}

#[tokio::test]
async fn no_script_runs_without_a_docker_command() {
    let mut bench = Bench::new(HostOs::Linux);
    bench.settings.binary = Some(bench.disk.path().join("nothing-here"));
    let runtime = bench.runtime();
    let (id, minute, cancel) = (id("kinhin-abc"), Duration::from_mins(1), CancellationToken::new());
    let script = Secret::new("true".to_owned());
    let run = runtime.exec_registration(&id, None, script, minute, &cancel).await;
    let streamed = runtime
        .stream_exec(&id, None, "true", minute, &cancel, &|_: &str| {})
        .await;
    for error in [run.unwrap_err(), streamed.unwrap_err()] {
        assert!(matches!(provider(&error), Error::NotInstalled { .. }));
    }
}

/// DockerRuntimeTests.testAwaitReadyTimesOut. A container that dies while it starts is removed by Docker, so it looks the same.
#[tokio::test(start_paused = true)]
async fn waiting_for_a_container_that_died_ends_with_the_time() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let (id, cancel) = (id("kinhin-abc"), CancellationToken::new());
    for (timeout, questions) in [(Duration::ZERO, 0), (Duration::from_secs(3), 3)] {
        let error = runtime.await_ready(&id, timeout, &cancel).await.unwrap_err();
        assert!(matches!(provider(&error), Error::NotReady(missing) if *missing == id));
        assert_eq!(
            error.to_string(),
            "runner in kinhin-abc did not start/register within the boot timeout"
        );
        assert_eq!(bench.docker.calls().len(), questions);
    }
    // No limit at all must not overflow.
    bench.docker.put_container("kinhin-abc", true);
    assert_eq!(runtime.await_ready(&id, Duration::MAX, &cancel).await.unwrap(), None);
}

#[tokio::test(start_paused = true)]
async fn cancelling_ends_every_call_that_can_take_long() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let (id, route) = (id("kinhin-abc"), route(IsolationMode::Shared));
    let minute = Duration::from_mins(1);
    let soon = || {
        let cancel = CancellationToken::new();
        let canceller = cancel.clone();
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(1500)).await;
            canceller.cancel();
        });
        cancel
    };

    let cancel = soon();
    let waited = runtime.await_ready(&id, minute, &cancel).await;
    assert!(matches!(waited, Err(RuntimeError::Cancelled)), "between two questions");
    assert_eq!(bench.docker.calls().len(), 2);

    for hanging in ["ps", "run", "exec"] {
        bench.docker.next(hanging, [Answer::Hangs]);
    }
    let waited = runtime.await_ready(&id, minute, &soon()).await;
    assert!(matches!(waited, Err(RuntimeError::Cancelled)), "during a question");
    let provisioned = runtime.provision(&id, &route, &soon()).await;
    assert!(matches!(provisioned, Err(RuntimeError::Cancelled)));
    let script = Secret::new("sleep 60".to_owned());
    let result = runtime.exec_registration(&id, None, script, minute, &soon()).await;
    assert!(matches!(result, Err(RuntimeError::Cancelled)));
    bench.docker.next("exec", [Answer::Hangs]);
    let streamed = runtime
        .stream_exec(&id, None, "tail -f log", minute, &soon(), &|_: &str| {})
        .await;
    assert!(matches!(streamed, Err(RuntimeError::Cancelled)));
}

// DockerRuntimeTests.testExecScriptUsesDockerExec
#[tokio::test]
async fn a_script_goes_over_standard_input_and_never_into_the_arguments() {
    let bench = Bench::new(HostOs::Windows);
    let runtime = bench.runtime();
    let (id, minute, cancel) = (id("kinhin-abc"), Duration::from_mins(1), CancellationToken::new());
    bench.docker.put_container("kinhin-abc", true);
    let script = Secret::new("register --token T0PS3CRET".to_owned());
    runtime
        .exec_registration(&id, None, script, minute, &cancel)
        .await
        .unwrap();

    let received = Arc::new(Mutex::new(String::new()));
    let sink = {
        let received = received.clone();
        move |chunk: &str| received.lock().unwrap().push_str(chunk)
    };
    runtime
        .stream_exec(&id, None, OUTPUT_SCRIPT, minute, &cancel, &sink)
        .await
        .unwrap();
    assert_eq!(*received.lock().unwrap(), "kinhin-conformance");

    let calls = bench.docker.calls();
    for (call, input) in calls.iter().zip(["register --token T0PS3CRET", OUTPUT_SCRIPT]) {
        assert_eq!(call.arguments, ["exec", "-i", "kinhin-abc", "/bin/bash", "-ls"]);
        assert_eq!(call.input.as_deref(), Some(input));
        assert_eq!(call.timeout, minute);
    }
}

// DockerRuntimeTests.testExistingInstanceIDsParsesPSOutput; the engine's own filter in Swift, InstanceNaming.isOurs
#[tokio::test]
async fn only_this_fleets_containers_are_instances() {
    let bench = Bench::new(HostOs::Linux);
    bench.docker.always(
        "ps",
        ok("kinhin-a\r\n  orchard-b \n\npostgres\nkinhin-../x\n\u{0}\u{1}garbage\nkinhin-\n"),
    );
    let ids = bench.runtime().existing_instance_ids().await.unwrap();
    let names: Vec<_> = ids.iter().map(ToString::to_string).collect();
    assert_eq!(names, ["kinhin-a", "orchard-b"]);
}

// DockerRuntimeTests.testStateDistinguishesRunningStoppedAndGone
#[tokio::test]
async fn a_state_is_running_stopped_or_gone() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let id = id("kinhin-a");
    // Another container whose name only starts the same.
    bench.docker.put_container("kinhin-ab", true);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Gone);
    bench.docker.put_container("kinhin-a", false);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Stopped);
    // One listing answers for many instances and only knows what exists, as in Swift.
    assert_eq!(
        runtime.states(from_ref(&id)).await.unwrap(),
        BTreeMap::from([(id.clone(), InstanceState::Running)])
    );
    bench.docker.put_container("kinhin-a", true);
    assert_eq!(runtime.state(&id).await.unwrap(), InstanceState::Running);

    // The daemon goes down between the two questions.
    bench.docker.put_container("kinhin-a", false);
    bench.docker.next("ps --all", [Answer::Result(failure(DAEMON_DOWN))]);
    assert!(runtime.state(&id).await.is_err());
}

// DockerRuntimeTests.testTeardownForceRemoves
#[tokio::test]
async fn a_removal_that_failed_is_an_error_and_one_with_nothing_to_remove_is_not() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let id = id("kinhin-a");
    bench.docker.put_container("kinhin-a", true);
    runtime.teardown(&id).await.unwrap();
    assert_eq!(bench.docker.calls()[0].arguments, ["rm", "--force", "kinhin-a"]);
    assert_eq!(bench.docker.containers(), [""; 0]);
    runtime.teardown(&id).await.unwrap();
    bench
        .docker
        .next("rm", [Answer::Result(failure("Error: container Not Found"))]);
    runtime.teardown(&id).await.unwrap();

    bench
        .docker
        .always("rm", failure("removal of container kinhin-a is already in progress"));
    assert_eq!(
        runtime.teardown(&id).await.unwrap_err().to_string(),
        "docker: removing container kinhin-a failed: removal of container kinhin-a is already in progress"
    );
}

/// Swift: `JobResourcesEngineTests`, what the container is started with.
#[tokio::test]
async fn a_container_gets_the_size_its_job_asked_for() {
    let bench = Bench::new(HostOs::Linux);
    let cancel = CancellationToken::new();
    let route = sized(route(IsolationMode::Shared));
    bench
        .runtime()
        .provision(&id("kinhin-abc"), &route, &cancel)
        .await
        .unwrap();
    let line = bench.docker.calls()[1].line();
    assert!(
        line.starts_with("run --detach --name kinhin-abc --cpus 6 --memory 12288M "),
        "{line}"
    );
    let logged = bench.logged();
    assert!(logged[0].contains("(6 vCPU, 12 GB"), "{logged:?}");
}
