//! Containers under `isolation: strict`: `GuestFirewallTests`, `ContainerSandboxTests` and `IsolationRuntimeTests` in Swift,
//! as far as they are about Docker.

use std::env::consts::EXE_SUFFIX;
use std::io::ErrorKind;
use std::time::Duration;

use kinhin_core::executable::TRUSTED_DIRECTORIES;
use kinhin_domain::{HostOs, IsolationMode, Runtime, RuntimeError};
use kinhin_runtimes::{ContainerSandbox, Error, HostInterface};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, failure, ok};
use crate::{Bench, id, make_executable, provider, route};

fn interfaces() -> Vec<HostInterface> {
    let interface = |name: &str, address: [u8; 4], prefix| HostInterface {
        name: name.to_owned(),
        address: address.into(),
        prefix,
    };
    vec![
        interface("bridge100", [192, 168, 64, 1], 24),
        interface("en0", [203, 0, 113, 20], 28),
    ]
}

fn strict_bench() -> Bench {
    let mut bench = Bench::new(HostOs::Linux);
    bench.host.interfaces = || Ok(interfaces());
    bench
}

async fn provision(bench: &Bench) -> Result<(), RuntimeError> {
    let route = route(IsolationMode::Strict);
    let cancel = CancellationToken::new();
    bench.runtime().provision(&id("kinhin-1"), &route, &cancel).await
}

// testDockerLoadsTheRulesFromAHelperInTheContainersNamespaceThenProbes, testAMissingImageIsBuiltFromTheEmbeddedSources
#[tokio::test]
async fn the_rules_are_loaded_from_a_helper_and_then_probed() {
    let bench = strict_bench();
    provision(&bench).await.unwrap();
    let calls = bench.docker.calls();
    let verbs = ["ps", "run", "image", "build", "run", "exec"];
    assert_eq!(bench.docker.verbs(), verbs);
    assert!(calls[1].line().contains(" --cap-drop ALL ") && calls[1].line().contains(" --dns 1.1.1.1 "));

    let tag = calls[2].arguments[2].clone();
    assert!(tag.starts_with("kinhin-firewall:") && tag.len() == 32, "{tag}");
    assert_eq!(calls[2].arguments, ["image", "inspect", &tag]);
    let context = std::path::Path::new(calls[3].arguments.last().unwrap());
    let file = context.join("Dockerfile").display().to_string();
    let directory = context.display().to_string();
    assert_eq!(
        calls[3].arguments,
        [
            "build", "--file", &file, "--target", "helper", "--tag", &tag, &directory
        ]
    );
    assert_eq!(calls[3].timeout, Duration::from_mins(15));
    assert_eq!(
        bench.leftovers(),
        [""; 0].map(std::path::PathBuf::from),
        "the context is removed"
    );

    let helper = format!(
        "run --rm --pull never --network container:kinhin-1 --cap-drop ALL --cap-add NET_ADMIN --read-only --security-opt \
         no-new-privileges {tag} apply 192.168.64.0/24 203.0.113.16/28"
    );
    assert_eq!(calls[4].line(), helper);
    assert_eq!(calls[5].arguments[..4], ["exec", "kinhin-1", "/bin/bash", "-c"]);
    assert!(calls[5].arguments[4].contains("for address in \"$gateway\" 203.0.113.20 192.168.64.1; do"));

    let later = id("kinhin-2");
    let strict = route(IsolationMode::Strict);
    bench
        .runtime()
        .provision(&later, &strict, &CancellationToken::new())
        .await
        .unwrap();
    let again: Vec<_> = bench.docker.verbs().split_off(verbs.len());
    assert_eq!(
        again,
        ["ps", "run", "image", "run", "exec"],
        "an image that is there is not built again"
    );
}

// testOtherModesGetNoFirewall
#[tokio::test]
async fn other_modes_get_no_firewall() {
    let bench = strict_bench();
    for (name, mode) in [("kinhin-1", IsolationMode::Shared), ("kinhin-2", IsolationMode::Off)] {
        bench
            .runtime()
            .provision(&id(name), &route(mode), &CancellationToken::new())
            .await
            .unwrap();
    }
    assert_eq!(bench.docker.verbs(), ["ps", "run", "ps", "run"]);
    assert!(!bench.docker.calls().iter().any(|call| call.line().contains("--dns")));
}

/// testAContainerTheRulesDoNotHoldInIsRemovedAndFailsProvision and testAFailedHelperRemovesTheDockerContainer, for every step
/// that can fail.
#[tokio::test]
async fn a_container_that_is_not_held_in_is_removed() {
    let leak = ShellRefusal {
        step: "kinhin-firewall-holds",
        answer: Answer::Result(kinhin_domain::ShellResult {
            exit_code: 1,
            stdout: "not blocked: 192.168.64.1: Connection refused\n".to_owned(),
            stderr: String::new(),
        }),
        message: "kinhin-1 is not held in: not blocked: 192.168.64.1: Connection refused",
    };
    let refusals = [
        leak,
        ShellRefusal {
            step: "kinhin-firewall-holds",
            answer: Answer::Result(ok("echoed kinhin-firewall-holds\n")),
            message: "kinhin-1 is not held in: echoed kinhin-firewall-holds",
        },
        ShellRefusal {
            step: "container:kinhin-1",
            answer: Answer::Result(failure("not permitted")),
            message: "loading the rules into kinhin-1 failed: not permitted",
        },
        ShellRefusal {
            step: "build",
            answer: Answer::Result(failure("no route to registry")),
            message: "failed: no route to registry (kinhin's log has the whole output)",
        },
    ];
    for ShellRefusal { step, answer, message } in refusals {
        let bench = strict_bench();
        bench.docker.next(step, [answer]);
        let error = provision(&bench).await.unwrap_err();
        assert!(matches!(provider(&error), Error::Firewall(_)));
        let text = error.to_string();
        assert!(
            text.starts_with("isolation: strict firewall: ") && text.ends_with(message),
            "{text}"
        );
        assert_eq!(bench.docker.verbs().last().unwrap(), "rm");
        assert_eq!(bench.docker.containers(), [""; 0]);
        assert_eq!(bench.leftovers().len(), 0);
    }
}

/// Swift shows hundreds of characters from the middle of the output.
#[tokio::test]
async fn a_failed_build_is_one_line_and_the_log_has_the_rest() {
    let bench = strict_bench();
    let output = "#5 [2/2] RUN go build\n------\n > [2/2] RUN go build:\n0.4 no space left on device\n------\nERROR: \
                  failed to solve: exit code: 1\n";
    bench.docker.next("build", [Answer::Result(failure(output))]);
    let error = provision(&bench).await.unwrap_err().to_string();
    let end = "failed: no space left on device (kinhin's log has the whole output)";
    assert!(error.ends_with(end) && !error.contains('\n'), "{error}");
    let logged = bench.logged();
    let line = logged.iter().find(|line| line.contains("#5 [2/2] RUN go build"));
    assert!(line.unwrap().contains("failed to solve"), "{logged:?}");

    let silent = strict_bench();
    silent.docker.next("build", [Answer::Result(failure(""))]);
    let error = provision(&silent).await.unwrap_err().to_string();
    assert!(error.contains("failed: exit 1 (kinhin's log"), "{error}");
}

struct ShellRefusal {
    step: &'static str,
    answer: Answer,
    message: &'static str,
}

#[tokio::test]
async fn a_step_that_does_not_run_at_all_also_removes_the_container() {
    for step in ["image inspect", "build", "container:kinhin-1", "kinhin-firewall-holds"] {
        let bench = strict_bench();
        bench.docker.next(step, [Answer::Missing]);
        let error = provision(&bench).await.unwrap_err();
        assert!(matches!(provider(&error), Error::Command(_)), "{step}");
        assert_eq!(bench.docker.containers(), [""; 0], "{step}");
        assert_eq!(bench.leftovers().len(), 0, "{step}");
    }
}

// testARecoveredStrictContainerIsProbedToo
#[tokio::test]
async fn a_container_that_was_there_gets_the_rules_again() {
    let bench = strict_bench();
    bench.docker.put_container("kinhin-1", false);
    provision(&bench).await.unwrap();
    assert_eq!(bench.docker.verbs(), ["ps", "start", "image", "build", "run", "exec"]);

    bench
        .docker
        .always("kinhin-firewall-holds", ok("reached 192.168.64.1\n"));
    bench.docker.always("rm --force", failure("device or resource busy"));
    let error = provision(&bench).await.unwrap_err();
    assert!(error.to_string().ends_with("is not held in: reached 192.168.64.1"));
    // The failed removal is only logged: the caller has the reason, and removes the instance again.
    assert_eq!(
        bench.logged().last().unwrap(),
        "kinhin-1: removing the container its firewall does not hold in failed: docker: removing container kinhin-1 failed: \
         device or resource busy"
    );
}

#[tokio::test]
async fn cancelling_while_the_firewall_loads_removes_the_container() {
    for step in ["image inspect", "build", "container:kinhin-1", "kinhin-firewall-holds"] {
        let bench = strict_bench();
        bench.docker.next(step, [Answer::Hangs]);
        let (runtime, cancel) = (bench.runtime(), CancellationToken::new());
        let (id, route) = (id("kinhin-1"), route(IsolationMode::Strict));
        let (result, ()) = tokio::join!(runtime.provision(&id, &route, &cancel), async {
            while !bench
                .docker
                .calls()
                .last()
                .is_some_and(|call| call.line().contains(step))
            {
                tokio::task::yield_now().await;
            }
            cancel.cancel();
        });
        assert!(matches!(result, Err(RuntimeError::Cancelled)), "{step}");
        assert_eq!(bench.docker.containers(), [""; 0], "{step}");
        assert_eq!(bench.leftovers().len(), 0, "{step}");
    }
}

/// `GuestFirewallImages.Builds` in Swift.
#[tokio::test]
async fn containers_that_start_together_build_the_image_once() {
    let bench = strict_bench();
    bench.docker.next("build", [Answer::Waits]);
    let (runtime, strict) = (bench.runtime(), route(IsolationMode::Strict));
    let (first, second, third) = (id("kinhin-1"), id("kinhin-2"), id("kinhin-3"));
    let (forever, given_up) = (CancellationToken::new(), CancellationToken::new());
    let inspections = || bench.docker.verbs().iter().filter(|verb| *verb == "image").count();
    let (one, two, three, ()) = tokio::join!(
        runtime.provision(&first, &strict, &forever),
        runtime.provision(&second, &strict, &forever),
        runtime.provision(&third, &strict, &given_up),
        async {
            while inspections() < 3 {
                tokio::task::yield_now().await;
            }
            given_up.cancel();
            // The third one gives up its place before the image is there.
            while !bench.docker.verbs().contains(&"rm".to_owned()) {
                tokio::task::yield_now().await;
            }
            bench.docker.release();
        }
    );
    one.unwrap();
    two.unwrap();
    assert!(matches!(three, Err(RuntimeError::Cancelled)));
    assert_eq!(bench.docker.verbs().iter().filter(|verb| *verb == "build").count(), 1);
    assert_eq!(bench.docker.containers(), ["kinhin-1", "kinhin-2"]);

    // When the first build fails, the one that waited builds itself.
    let bench = strict_bench();
    bench.docker.next("build", [Answer::Hangs]);
    let (runtime, given_up) = (bench.runtime(), CancellationToken::new());
    let (one, two, ()) = tokio::join!(
        runtime.provision(&first, &strict, &given_up),
        runtime.provision(&second, &strict, &forever),
        async {
            while bench.docker.verbs().iter().filter(|verb| *verb == "image").count() < 2 {
                tokio::task::yield_now().await;
            }
            given_up.cancel();
        }
    );
    assert!(matches!(one, Err(RuntimeError::Cancelled)));
    two.unwrap();

    // The one that waited cannot tell whether the image is there now.
    let bench = strict_bench();
    let absent = || Answer::Result(failure("No such image"));
    bench.docker.next("image", [absent(), absent(), Answer::Missing]);
    bench.docker.next("build", [Answer::Waits]);
    let runtime = bench.runtime();
    let (one, two, ()) = tokio::join!(
        runtime.provision(&first, &strict, &forever),
        runtime.provision(&second, &strict, &forever),
        async {
            while bench.docker.verbs().iter().filter(|verb| *verb == "image").count() < 2 {
                tokio::task::yield_now().await;
            }
            bench.docker.release();
        }
    );
    one.unwrap();
    assert!(matches!(provider(&two.unwrap_err()), Error::Command(_)));
    assert_eq!(bench.docker.containers(), ["kinhin-1"]);
}

#[tokio::test]
async fn a_build_context_that_cannot_be_written_or_removed_is_told() {
    let mut nowhere = strict_bench();
    nowhere.host.temporary_directory = nowhere.disk.path().join("missing");
    let full = strict_bench();
    full.files.fail(Call::Write, 2, ErrorKind::StorageFull);
    for bench in [&nowhere, &full] {
        let error = provision(bench).await.unwrap_err();
        assert!(matches!(provider(&error), Error::FirewallContext(_)));
        let text = error.to_string();
        assert!(
            text.starts_with("isolation: strict firewall: writing the build context failed: "),
            "{text}"
        );
        assert_eq!(bench.docker.containers(), [""; 0]);
        assert_eq!(bench.leftovers().len(), 0);
    }
}

#[tokio::test]
async fn a_build_context_that_is_already_gone_costs_only_a_warning() {
    let bench = strict_bench();
    bench.docker.next("build", [Answer::RemovesItsContext]);
    provision(&bench).await.unwrap();
    let logged = bench.logged();
    let warning = "firewall: could not remove the build context: ";
    assert!(logged.last().unwrap().starts_with(warning), "{logged:?}");
}

#[tokio::test]
async fn unknown_addresses_leave_the_private_ranges_blocked_and_are_logged() {
    let mut bench = strict_bench();
    bench.host.interfaces = || Err(ErrorKind::PermissionDenied.into());
    provision(&bench).await.unwrap();
    assert!(bench.docker.calls()[4].line().ends_with(" apply"));
    let logged = bench.logged();
    assert!(
        logged.contains(
            &"firewall: this machine's addresses cannot be read, so only the private ranges are blocked: permission denied"
                .to_owned()
        ),
        "{logged:?}"
    );
}

/// Every container shares one VM on these hosts.
#[tokio::test]
async fn strict_is_refused_where_containers_share_a_vm() {
    for os in [HostOs::MacOs, HostOs::Windows] {
        let mut bench = Bench::new(os);
        let error = provision(&bench).await.unwrap_err();
        assert!(matches!(provider(&error), Error::StrictRefused(_)));
        assert_eq!(bench.docker.calls().len(), 0);
        // A shared task, whose user accepted that. It still gets the limits.
        bench.settings.accepts_shared_kernel = true;
        provision(&bench).await.unwrap();
        assert!(bench.docker.calls()[1].line().contains("--cap-drop ALL"));
        assert_eq!(bench.docker.verbs().last().unwrap(), "exec");
    }
}

// ContainerSandboxTests, "Launch" and "Refusal"
#[tokio::test]
async fn a_sandbox_that_is_not_installed_starts_nothing() {
    let mut bench = strict_bench();
    bench.settings.sandbox = Some(ContainerSandbox::GVisor);
    let bin = bench.disk.path().join("bin");
    std::fs::create_dir(&bin).unwrap();
    bench.host.path = Some(bin.clone().into_os_string());
    // Every place it is looked for, `bin` and its own directory too: this machine may have it.
    for nth in 1..=TRUSTED_DIRECTORIES.len() + 2 {
        bench.files.fail(Call::CheckExecutable, nth, ErrorKind::NotFound);
    }
    let error = provision(&bench).await.unwrap_err();
    assert!(matches!(
        provider(&error),
        Error::SandboxMissing(ContainerSandbox::GVisor)
    ));
    assert_eq!(
        error.to_string(),
        "docker.runtime_sandbox: gvisor needs the runsc binary on this host, and none was found (checked PATH, \
         /usr/local/bin, /usr/bin and /opt/gvisor). Install gVisor so the Docker daemon can run runsc containers, or remove \
         docker.runtime_sandbox (docs/isolation.md)"
    );
    assert_eq!(bench.docker.calls().len(), 0);

    // Other containers do not need it.
    let shared = route(IsolationMode::Shared);
    bench
        .runtime()
        .provision(&id("kinhin-2"), &shared, &CancellationToken::new())
        .await
        .unwrap();
    assert!(!bench.docker.calls()[1].line().contains("--runtime"));

    make_executable(&bin.join(format!("runsc{EXE_SUFFIX}")));
    provision(&bench).await.unwrap();
    assert!(
        bench.docker.calls()[3]
            .line()
            .contains(" --runtime runsc --cap-drop ALL ")
    );
}
