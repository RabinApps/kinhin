//! Windows containers, over a scripted `docker`.

use std::collections::BTreeMap;
use std::sync::Mutex;
use std::time::Duration;

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::{DockerPlatform, HostOs, IsolationMode, RegistrationRequest, Runtime, RuntimeHealth, Secret};
use kinhin_runtimes::Error;
use kinhin_testkit::forge::FakeForge;
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, failure, ok};
use crate::{Bench, id, provider, route, sized};

fn bench(os: HostOs) -> Bench {
    let mut bench = Bench::new(os);
    bench.settings.platform = DockerPlatform::WindowsAmd64;
    bench
}

#[tokio::test]
async fn docker_has_to_run_windows_containers() {
    let switch = "Docker runs Linux containers, and docker.platform is windows/amd64 — choose \"Switch to Windows \
                  containers\" in Docker Desktop's menu";
    let down = "the Docker daemon is not reachable — start Docker Desktop";
    let broken = |why: &str| RuntimeHealth::Broken(why.to_owned());
    for (answer, expected) in [
        (Answer::Result(ok("windows\r\n")), RuntimeHealth::Ready),
        (Answer::Result(ok("linux\n")), broken(switch)),
        (Answer::Result(failure("gone")), broken(down)),
        (Answer::Missing, broken(down)),
    ] {
        let bench = bench(HostOs::Windows);
        bench.docker.next("OSType", [answer]);
        assert_eq!(bench.runtime().health().await, expected);
    }
    for os in [HostOs::MacOs, HostOs::Linux] {
        let elsewhere = "docker.platform is windows/amd64, and only a Windows PC runs Windows containers";
        assert_eq!(bench(os).runtime().health().await, broken(elsewhere));
    }
}

#[tokio::test]
async fn a_container_has_a_kernel_of_its_own_and_no_flag_that_windows_refuses() {
    let mut bench = bench(HostOs::Windows);
    bench.settings.cpus = 3;
    let (id, cancel) = (id("kinhin-abc"), CancellationToken::new());
    let runtime = bench.runtime();
    let route = route(IsolationMode::Shared);
    runtime.provision(&id, &route, &cancel).await.unwrap();
    let calls = bench.docker.calls();
    let run = calls.last().unwrap();
    let (command, idle) = run.arguments.split_at(run.arguments.len() - 1);
    assert_eq!(
        command.join(" "),
        "run --detach --name kinhin-abc --isolation hyperv --cpus 3 --memory 4096M --platform windows/amd64 --rm img \
         powershell -NoLogo -NoProfile -Command"
    );
    assert_eq!(idle, ["while ($true) { Start-Sleep -Seconds 3600 }"]);
    // It may have to download the image first.
    assert_eq!(run.timeout, Duration::from_mins(30));
    assert_eq!(
        bench.logged(),
        ["kinhin-abc: starting Windows container from img (3 vCPU, 4 GB, windows/amd64)"]
    );
    runtime.teardown(&id).await.unwrap();
    assert_eq!(bench.docker.containers(), [""; 0]);
    runtime.provision(&id, &sized(route), &cancel).await.unwrap();
    let line = bench.docker.calls().last().unwrap().line();
    assert!(line.contains(" --cpus 6 --memory 12288M "), "{line}");
}

#[tokio::test]
async fn an_image_that_cannot_run_is_an_error() {
    let bench = bench(HostOs::Windows);
    let why = "docker: no matching manifest for windows/amd64 in the manifest list entries.";
    bench.docker.always("run", failure(why));
    let provisioned = bench
        .runtime()
        .provision(
            &id("kinhin-a"),
            &route(IsolationMode::Shared),
            &CancellationToken::new(),
        )
        .await;
    assert_eq!(
        provisioned.unwrap_err().to_string(),
        format!("docker: starting a container from img failed: {why}")
    );
}

#[tokio::test]
async fn strict_starts_nothing_also_where_a_shared_kernel_is_accepted() {
    for accepts_shared_kernel in [false, true] {
        let mut bench = bench(HostOs::Windows);
        bench.settings.accepts_shared_kernel = accepts_shared_kernel;
        let provisioned = bench
            .runtime()
            .provision(
                &id("kinhin-a"),
                &route(IsolationMode::Strict),
                &CancellationToken::new(),
            )
            .await;
        let error = provisioned.unwrap_err();
        assert!(matches!(provider(&error), Error::StrictRefused(_)));
        assert!(
            error.to_string().contains("no firewall for Windows containers"),
            "{error}"
        );
        assert_eq!(bench.docker.calls().len(), 0);
    }
}

/// The arguments and the input of a script in a container.
async fn exec(script: &str) -> (Vec<String>, String) {
    let bench = bench(HostOs::Windows);
    let id = id("kinhin-a");
    bench.docker.put_container(id.as_str(), true);
    let (script, cancel) = (Secret::new(script.to_owned()), CancellationToken::new());
    let runtime = bench.runtime();
    let ran = runtime.exec_registration(&id, None, script, Duration::from_secs(9), &cancel);
    ran.await.unwrap();
    let call = bench.docker.calls().pop().unwrap();
    assert_eq!(call.timeout, Duration::from_secs(9));
    (call.arguments, call.input.unwrap())
}

#[tokio::test]
async fn a_script_goes_to_powershell_over_standard_input() {
    let script = "$token = 'geheim é'\nexit 3";
    let (arguments, input) = exec(script).await;
    assert_eq!(
        arguments[..arguments.len() - 1].join(" "),
        "exec -i kinhin-a powershell -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command"
    );
    // Neither may need quoting on its way through Docker.
    assert!(!arguments.concat().contains('"'), "{arguments:?}");
    assert!(input.is_ascii() && !input.contains('\n'), "{input}");
    assert_eq!(BASE64_STANDARD.decode(input).unwrap(), script.as_bytes());
}

/// What the arguments after the name of the container do, in the PowerShell of this machine.
#[cfg(windows)]
#[tokio::test]
async fn powershell_runs_the_whole_script_and_hands_on_how_it_ended() {
    use std::io::Write as _;
    use std::process::{Command, Stdio};

    for (script, code, said) in [
        (
            "$text = 'é🙂'\n\nif ($text.Length -eq 3) {\n\n  'as it was'\n}\nexit 3",
            3,
            "as it was",
        ),
        ("'fine'", 0, "fine"),
        (
            "$ErrorActionPreference = 'Stop'\nGet-Item C:\\not-there\n'went on'",
            1,
            "",
        ),
    ] {
        let (arguments, input) = exec(script).await;
        let mut child = Command::new(&arguments[3])
            .args(&arguments[4..])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap();
        child.stdin.take().unwrap().write_all(input.as_bytes()).unwrap();
        let output = child.wait_with_output().unwrap();
        assert_eq!(output.status.code(), Some(code), "{output:?}");
        assert_eq!(String::from_utf8_lossy(&output.stdout).trim_end(), said);
    }
}

#[tokio::test]
async fn live_output_comes_from_powershell_too() {
    let bench = bench(HostOs::Windows);
    bench.docker.put_container("kinhin-a", true);
    bench.docker.next("exec", [Answer::Result(ok("a step\n"))]);
    let (id, cancel, heard) = (id("kinhin-a"), CancellationToken::new(), Mutex::new(String::new()));
    let sink = |chunk: &str| heard.lock().unwrap().push_str(chunk);
    let runtime = bench.runtime();
    let ended = runtime.stream_exec(&id, None, "tail", Duration::from_secs(1), &cancel, &sink);
    ended.await.unwrap();
    let call = bench.docker.calls().pop().unwrap();
    assert_eq!(call.arguments.get(3).unwrap(), "powershell");
    assert_eq!(BASE64_STANDARD.decode(call.input.unwrap()).unwrap(), b"tail");
    assert_eq!(heard.into_inner().unwrap(), "a step\n");
}

#[tokio::test]
async fn a_runner_is_registered_with_the_script_for_windows() {
    let route = route(IsolationMode::Shared);
    let script = async |runtime: &dyn Runtime, forge: &FakeForge| {
        let request = RegistrationRequest {
            forge,
            token: &Secret::new("GT".to_owned()),
            runner_tokens: &BTreeMap::new(),
            instance: &id("kinhin-1"),
            runner_count: 1,
            route: &route,
            labels: None,
        };
        runtime.registration_script(request).await
    };
    let containers = bench(HostOs::Windows).runtime();
    let github = script(&containers, &FakeForge::github()).await.unwrap();
    assert!(github.expose().contains("$env:ACTIONS_RUNNER_INPUT_TOKEN = 'GT'"));
    for (forge, program) in [
        (FakeForge::gitea(), "gitea-runner.exe"),
        (FakeForge::buildkite(), "buildkite-agent.exe"),
        (FakeForge::azure_devops(), "Agent.Listener.exe"),
    ] {
        let script = script(&containers, &forge).await.unwrap();
        assert!(script.expose().contains(program), "{program}");
    }
    let bitbucket = script(&containers, &FakeForge::bitbucket()).await.unwrap_err();
    assert!(
        bitbucket
            .to_string()
            .contains("a Bitbucket runner in a Windows container"),
        "{bitbucket}"
    );
    let vms = crate::hyperv::machines();
    let github = script(&vms, &FakeForge::github()).await.unwrap();
    assert!(github.expose().contains("Start-ScheduledTask"));
    let gitea = script(&vms, &FakeForge::gitea()).await.unwrap_err();
    assert!(gitea.to_string().contains("a Gitea runner in a Hyper-V VM"), "{gitea}");
}
