//! A VM from its clone to its removal, and what it registers with.

use std::collections::BTreeMap;
use std::io::ErrorKind;
use std::time::Duration;

use kinhin_bootstrap::vm::{LOGIN_PATH, shared_guest_script, strict_guest_script};
use kinhin_domain::{
    HostOs, InstanceState, IsolationMode, RegistrationRequest, RepoRoute, Runtime, RuntimeError, RuntimeHealth,
    RuntimeId, Secret,
};
use kinhin_runtimes::{Error, TART_INSTALL_COMMAND};
use kinhin_testkit::forge::FakeForge;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::conformance::{Subject, check_lifecycle, check_unreachable};
use tokio_util::sync::CancellationToken;

use super::{Mac, Run, provision, ready};
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route, sized};

const LIST: &str = "list --format json";
const SIZE: &str = "set kinhin-a --cpu 4 --memory 8192";

fn shared() -> RepoRoute {
    route(IsolationMode::Shared)
}

#[tokio::test(start_paused = true)]
async fn it_passes_the_conformance_suite() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    assert_eq!(runtime.id(), RuntimeId::Tart);
    let subject = Subject {
        runtime: &runtime,
        route: &shared(),
        ids: [&id("kinhin-a"), &id("kinhin-b")],
    };
    check_lifecycle(&subject).await.unwrap();
    assert_eq!(mac.tool().containers(), ["tahoe-base"]);
    let left = std::fs::read_dir(mac.state("tart-runs")).unwrap().count();
    assert_eq!((left, mac.pin("kinhin-a").exists()), (0, false));
}

#[tokio::test(start_paused = true)]
async fn it_never_mistakes_an_unreachable_tart_for_an_empty_one() {
    let (broken, gone, mut uninstalled, mut linux) = (Mac::new(), Mac::new(), Mac::new(), Mac::new());
    broken.tool().always("", failure("Error: no"));
    gone.tool().next("", (0..40).map(|_| Answer::Missing));
    uninstalled.settings.binary = Some(uninstalled.bench.disk.path().join("nothing-here"));
    linux.bench.host.os = HostOs::Linux;
    for mac in [&broken, &gone, &uninstalled, &linux] {
        let subject = Subject {
            runtime: &mac.runtime(),
            route: &shared(),
            ids: [&id("kinhin-a"), &id("kinhin-b")],
        };
        check_unreachable(&subject).await.unwrap();
        assert!(mac.runtime().is_macos("base").await);
        assert_eq!(mac.runtime().guest_os("base").await, None);
        assert!(ready(&mac.runtime(), "kinhin-a").await.is_err());
        assert!(mac.runtime().usage(&CancellationToken::new()).await.is_err());
    }
    for (mac, message) in [
        (&broken, "tart list --quiet failed: Error: no"),
        (&uninstalled, "Tart is not installed (tart was not found)."),
        (&linux, "Tart VMs only run on a Mac"),
    ] {
        let error = mac.runtime().existing_instance_ids().await.unwrap_err();
        assert_eq!(error.to_string(), message);
    }
}

// TartParsingTests.testListThrowsWhenNeitherListingCanBeRead
#[tokio::test]
async fn a_list_that_nobody_can_read_is_an_error() {
    let mac = Mac::new();
    mac.tool().next("list --format", [Answer::Result(ok("not json"))]);
    mac.tool().next("list --quiet", [Answer::Result(ok("base\n"))]);
    let error = mac.runtime().existing_instance_ids().await.unwrap_err().to_string();
    assert!(
        error.starts_with("tart list failed: could not read the output: expected"),
        "{error}"
    );
    // An older Tart has no JSON.
    mac.tool().always("list --format", failure("unknown option"));
    let table = "kinhin-a\tbase\trunning\nkinhin-b\tbase\tstopped\nbase\tx\tstopped\n";
    mac.tool()
        .next("list --quiet", [Answer::Result(ok(table)), Answer::Result(ok("\n"))]);
    let runtime = mac.runtime();
    assert_eq!(
        runtime.existing_instance_ids().await.unwrap(),
        [id("kinhin-a"), id("kinhin-b")]
    );
    assert_eq!(runtime.state(&id("kinhin-b")).await.unwrap(), InstanceState::Stopped);
    assert_eq!(mac.runtime().existing_instance_ids().await.unwrap(), []);
}

#[tokio::test(start_paused = true)]
async fn a_vm_is_cloned_sized_and_started_and_an_old_one_only_started() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &shared()).await.unwrap();
    let start = [LIST, "clone tahoe-base kinhin-a", SIZE, "run --help"];
    assert_eq!(mac.lines(), start);
    let run = ["run", "--no-graphics", "--no-clipboard", "--no-audio", "kinhin-a"];
    assert_eq!(mac.started()[0].arguments, run);
    assert_eq!(mac.bench.logged(), ["kinhin-a: cloning from tahoe-base"]);

    // It runs already.
    provision(&runtime, "kinhin-a", &shared()).await.unwrap();
    assert_eq!(mac.started().len(), 1);
    // It was stopped before a new kinhin found it.
    mac.tool().put_container("kinhin-a", false);
    provision(&mac.runtime(), "kinhin-a", &shared()).await.unwrap();
    assert_eq!(mac.started().len(), 2);
    let clones = mac.lines().iter().filter(|line| line.starts_with("clone")).count();
    assert_eq!(clones, 1);
}

#[tokio::test(start_paused = true)]
async fn a_vm_gets_the_size_its_job_asked_for() {
    let mac = Mac::new();
    provision(&mac.runtime(), "kinhin-a", &sized(shared())).await.unwrap();
    let size = "set kinhin-a --cpu 6 --memory 12288".to_owned();
    assert!(mac.lines().contains(&size), "{:?}", mac.lines());
}

// TartDiskGrowTests: the fake's disks have 50 GB.
#[tokio::test(start_paused = true)]
async fn a_disk_only_grows() {
    for (wanted, grows) in [(80, true), (50, false), (20, false)] {
        let mut mac = Mac::new();
        mac.settings.disk_gb = Some(wanted);
        provision(&mac.runtime(), "kinhin-a", &shared()).await.unwrap();
        let grow = format!("set kinhin-a --disk-size {wanted}");
        assert_eq!(mac.lines().contains(&grow), grows, "{wanted}");
    }
}

#[tokio::test(start_paused = true)]
async fn whatever_fails_before_the_start_is_an_error_and_nothing_starts() {
    for (command, nth) in [("clone", 1), ("set", 1), ("list", 2), ("--disk-size", 1)] {
        let mut mac = Mac::new();
        mac.settings.disk_gb = Some(80);
        let image = r#"[{"Name": "tahoe-base", "Source": "local", "State": "stopped"}]"#;
        let good = (1..nth).map(|_| Answer::Result(ok(image)));
        mac.tool().next(command, good.chain([Answer::Missing]));
        assert!(
            provision(&mac.runtime(), "kinhin-a", &shared()).await.is_err(),
            "{command}"
        );
        assert_eq!(mac.started(), [], "{command}");
    }
    let mac = Mac::new();
    mac.tool().always("clone", failure("Error: no such image"));
    let error = provision(&mac.runtime(), "kinhin-a", &shared()).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "tart clone tahoe-base kinhin-a failed: Error: no such image"
    );
}

#[tokio::test(start_paused = true)]
async fn a_cancelled_start_starts_nothing() {
    for command in ["clone", "run --help"] {
        let mac = Mac::new();
        mac.tool().next(command, [Answer::Hangs]);
        let (runtime, id, cancel) = (mac.runtime(), id("kinhin-a"), CancellationToken::new());
        let route = shared();
        let (result, ()) = tokio::join!(runtime.provision(&id, &route, &cancel), async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        });
        assert!(matches!(result, Err(RuntimeError::Cancelled)), "{command}: {result:?}");
        assert_eq!(mac.started(), [], "{command}");
    }
}

#[tokio::test(start_paused = true)]
async fn a_start_that_fails_is_an_error() {
    let mac = Mac::new();
    mac.plan([Run::Missing]);
    let error = provision(&mac.runtime(), "kinhin-a", &shared()).await.unwrap_err();
    assert!(error.to_string().starts_with("Failed to launch process: "), "{error}");
    for call in [Call::CreateDir, Call::Open, Call::Truncate] {
        let mac = Mac::new();
        mac.bench.files.fail(call, 1, ErrorKind::PermissionDenied);
        assert!(
            provision(&mac.runtime(), "kinhin-a", &shared()).await.is_err(),
            "{call:?}"
        );
        assert_eq!(mac.started(), [], "{call:?}");
    }
}

#[tokio::test(start_paused = true)]
async fn the_end_of_a_vm_is_noted_once() {
    for (is_success, text) in [
        (true, "tart run exited"),
        (false, "tart run ended: exit status: 1: Guest panicked"),
    ] {
        let mac = Mac::new();
        let runtime = mac.runtime();
        provision(&runtime, "kinhin-a", &shared()).await.unwrap();
        assert_eq!(runtime.state(&id("kinhin-a")).await.unwrap(), InstanceState::Running);
        std::fs::write(mac.state("tart-runs/kinhin-a.log"), "Guest panicked\n").unwrap();
        mac.tool().put_container("kinhin-a", false);
        mac.end(is_success);
        // The listing of a moment ago is not used after that.
        for _ in 0..2 {
            assert_eq!(runtime.state(&id("kinhin-a")).await.unwrap(), InstanceState::Stopped);
        }
        assert_eq!(mac.bench.logged()[1..], [format!("kinhin-a: {text}")]);
    }
}

#[tokio::test(start_paused = true)]
async fn an_address_is_waited_for() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &shared()).await.unwrap();
    let wrong = [failure("no IP"), ok("nonsense\n"), ok("999.1.1.1"), ok("192.168.064.3")];
    mac.tool().next("ip", wrong.map(Answer::Result));
    let address = ready(&runtime, "kinhin-a").await.unwrap();
    assert_eq!(address.as_deref(), Some("192.168.64.3"));

    mac.tool().always("ip", failure("no IP"));
    let error = ready(&runtime, "kinhin-a").await.unwrap_err();
    assert!(matches!(provider(&error), Error::NoAddress(_)), "{error}");
    let (vm, cancel, minute) = (id("kinhin-a"), CancellationToken::new(), Duration::from_mins(1));
    let (result, ()) = tokio::join!(runtime.await_ready(&vm, minute, &cancel), async {
        tokio::time::sleep(Duration::from_millis(700)).await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(RuntimeError::Cancelled)), "{result:?}");
}

#[tokio::test(start_paused = true)]
async fn a_removal_goes_on_as_far_as_it_can() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &shared()).await.unwrap();
    mac.tool()
        .next("stop", [Answer::Result(failure("Error: busy")), Answer::Missing]);
    mac.tool()
        .next("delete", [Answer::Result(failure("Error: locked")), Answer::Missing]);
    let error = runtime.teardown(&id("kinhin-a")).await.unwrap_err();
    assert_eq!(error.to_string(), "tart delete kinhin-a failed: Error: locked");
    assert!(runtime.teardown(&id("kinhin-a")).await.is_err());
    let logged = mac.bench.logged();
    assert_eq!(logged[1], "kinhin-a: stopping VM failed: Error: busy");
    assert!(
        logged[2].starts_with("kinhin-a: stopping VM failed: Failed to launch"),
        "{logged:?}"
    );
    // It is stopped, and goes away between the two commands. What it left cannot be removed.
    mac.tool().put_container("kinhin-a", false);
    let gone = failure("the specified VM \"kinhin-a\" does not exist");
    mac.tool().next("delete", [Answer::Result(gone)]);
    for nth in [1, 2] {
        mac.bench.files.fail(Call::RemoveFile, nth, ErrorKind::PermissionDenied);
    }
    runtime.teardown(&id("kinhin-a")).await.unwrap();
    let logged = mac.bench.logged();
    assert!(
        logged[3].starts_with("kinhin-a: removing the pinned SSH host key failed: "),
        "{logged:?}"
    );
    assert!(
        logged[4].starts_with("kinhin-a: removing the log of its start failed: "),
        "{logged:?}"
    );
}

#[tokio::test]
async fn images_are_looked_for_by_name_and_read_for_their_system() {
    let mac = Mac::new();
    mac.tool().put_container("tahoe-base", false);
    let runtime = mac.runtime();
    let missing = runtime.missing_images(&["tahoe-base", "other"]).await.unwrap();
    assert_eq!(missing, ["other"]);
    for (answer, system) in [
        (r#"{"OS":"linux"}"#, Some(HostOs::Linux)),
        (r#"{"OS":"darwin"}"#, Some(HostOs::MacOs)),
        (r#"{"OS":"plan9"}"#, None),
        ("?", None),
    ] {
        let answers = [answer, answer].map(|answer| Answer::Result(ok(answer)));
        mac.tool().next("get", answers);
        assert_eq!(runtime.guest_os("tahoe-base").await, system);
        assert_eq!(runtime.is_macos("tahoe-base").await, system != Some(HostOs::Linux));
    }
    mac.tool().next("list", [Answer::Missing]);
    assert!(mac.runtime().missing_images(&["other"]).await.is_err());
}

// TartHealthTests
#[tokio::test]
async fn health_says_what_to_do() {
    let missing = |tool: &str, fix: &str| RuntimeHealth::Missing {
        tool: tool.to_owned(),
        fix: fix.to_owned(),
    };
    let broken = |why: &str| RuntimeHealth::Broken(why.to_owned());
    let killed = missing("tart (notarization rollback)", "reinstall from the OpenAI tap");
    let ended = |exit_code| {
        let mut result = failure("dyld: no");
        result.exit_code = exit_code;
        Answer::Result(result)
    };
    let nothing = || Answer::Result(ok(""));
    let amfi = || Answer::Result(ok("kernel: AMFI: code signature validation failed"));
    let repeated = "Filtering the log data using \"eventMessage CONTAINS[c] 'AMFI'\"\nTimestamp  Ty Process";
    let slow = RuntimeHealth::TimedOut(
        "`tart --version` did not answer in time. The Mac may be busy: check again before you reinstall anything"
            .to_owned(),
    );
    for (version, log, expected) in [
        (ended(137), nothing(), killed.clone()),
        (ended(9), nothing(), killed.clone()),
        (ended(1), amfi(), killed.clone()),
        (ended(124), amfi(), killed),
        (ended(1), nothing(), broken("exited with code 1: dyld: no")),
        (
            ended(1),
            Answer::Result(ok(repeated)),
            broken("exited with code 1: dyld: no"),
        ),
        (ended(124), nothing(), slow.clone()),
        (ended(124), Answer::Missing, slow),
    ] {
        let mac = Mac::new();
        let is_signal = matches!(&version, Answer::Result(result) if [137, 9].contains(&result.exit_code));
        mac.tool().next("--version", [version]);
        mac.tool().next("show", [log]);
        assert_eq!(mac.runtime().health().await, expected);
        // The log has the search itself, which must not count, and "start" is no Tart.
        let calls = mac.tool().calls();
        let words = calls.iter().flat_map(|call| &call.arguments);
        let searches: Vec<_> = words.filter(|word| word.contains("eventMessage")).collect();
        assert_eq!(searches.len(), usize::from(!is_signal));
        for search in searches {
            let start = r"process != 'log' AND eventMessage MATCHES[c] '(?s).*\\btart\\b.*' AND (";
            assert!(search.starts_with(start), "{search}");
        }
    }
    let mac = Mac::new();
    assert_eq!(mac.runtime().health().await, RuntimeHealth::Ready);
    mac.tool().next("--version", [Answer::Missing]);
    let health = format!("{:?}", mac.runtime().health().await);
    assert!(health.starts_with("Broken(\"Failed to launch"), "{health}");

    let mut mac = Mac::new();
    mac.settings.softnet = true;
    assert_eq!(mac.runtime().health().await, RuntimeHealth::Ready);
    mac.bench.host.path = None;
    let no_softnet =
        "softnet was not found, and tart_softnet: true needs it; install it with: brew install openai/tools/softnet";
    assert_eq!(mac.runtime().health().await, broken(no_softnet));
    mac.settings.binary = Some(mac.bench.disk.path().join("nothing-here"));
    assert_eq!(mac.runtime().health().await, missing("tart", TART_INSTALL_COMMAND));
    mac.bench.host.os = HostOs::Windows;
    assert_eq!(mac.runtime().health().await, broken("Tart VMs only run on a Mac"));
}

pub(super) async fn script(route: &RepoRoute, runner_count: usize) -> String {
    let request = RegistrationRequest {
        forge: &FakeForge::gitea(),
        token: &Secret::new("GT".to_owned()),
        runner_tokens: &BTreeMap::new(),
        instance: &id("kinhin-1"),
        runner_count,
        route,
        labels: None,
    };
    let script = Mac::new().runtime().registration_script(request).await;
    script.map_or_else(|error| error.to_string(), |script| script.expose().clone())
}

/// What cannot be done is refused, in the VM and in its script.
#[tokio::test]
async fn what_cannot_be_registered_is_refused_by_name() {
    let outside = RepoRoute {
        outside_runner: true,
        ..shared()
    };
    let refused = "kinhin-1 keeps its runner outside the VM: it needs the credential of one runner";
    assert_eq!(script(&outside, 1).await, refused);
    let sudo = RepoRoute {
        runner_user_sudo: true,
        ..route(IsolationMode::Strict)
    };
    let refused = "kinhin-1: strict runners that share a VM cannot have sudo. Turn runner_user_sudo off, or set \
                   runners_per_vm: 1";
    assert_eq!(script(&sudo, 2).await, refused);
    assert!(script(&sudo, 1).await.starts_with(LOGIN_PATH));
}

/// The scripts themselves are tested where they are made.
#[tokio::test]
async fn a_script_gives_runners_the_path_of_a_login_and_locks_a_shared_vm_first() {
    let (one, two) = (script(&shared(), 1).await, script(&shared(), 2).await);
    let guard = shared_guest_script();
    assert!(one.starts_with(LOGIN_PATH) && !one.contains(&guard));
    assert!(two.starts_with(&format!("{LOGIN_PATH}{guard}")));
    assert!(one.contains("GT") && two.contains("GT"));
    assert!(!two.contains("kinhin-netgate"));
    let strict = route(IsolationMode::Strict);
    let (alone, parted) = (script(&strict, 1).await, script(&strict, 2).await);
    assert!(alone.starts_with(LOGIN_PATH) && !alone.contains("kinhin-netgate"));
    let first = format!("{LOGIN_PATH}{guard}{}", strict_guest_script(2));
    assert!(parted.starts_with(&first) && !first.contains("GT") && parted.contains("GT"));
}

/// A name with a `/` is one in a registry, where Tart gets it from.
#[tokio::test(start_paused = true)]
async fn an_image_that_is_not_there_is_named_before_a_clone() {
    let mac = Mac::new();
    let of = |image: &str| RepoRoute {
        image: image.to_owned(),
        ..shared()
    };
    let error = provision(&mac.runtime(), "kinhin-a", &of("mine")).await.unwrap_err();
    let message = "the Tart image mine is not on this Mac. Make it with: kinhin image prepare --target mine, or set \
                   `image:` to one that `tart list` shows";
    assert_eq!(error.to_string(), message);
    // The first list can be an older one.
    assert_eq!(mac.lines(), [LIST, LIST]);
    provision(&mac.runtime(), "kinhin-a", &of("ghcr.io/a/b")).await.unwrap();
}

/// `StorageLocations`: every `tart` works in the folder of the config, and none makes one where its disk is missing.
#[tokio::test(start_paused = true)]
async fn vms_can_be_on_another_disk() {
    let mut mac = Mac::new();
    let home = mac.bench.disk.path().join("tart");
    mac.settings.tart_home = Some(home.clone());
    provision(&mac.runtime(), "kinhin-a", &shared()).await.unwrap();
    assert_eq!(mac.started()[0].home.as_ref(), Some(&home));
    let calls = mac.tool().calls();
    assert!(calls.iter().all(|call| call.tart_home.as_deref() == home.to_str()));

    let mut away = Mac::new();
    away.settings.tart_home = Some("/Volumes/no-such-disk/tart".into());
    let error = provision(&away.runtime(), "kinhin-a", &shared())
        .await
        .unwrap_err()
        .to_string();
    let why = "tart_home (Tart home, /Volumes/no-such-disk/tart) is not ready: the volume /Volumes/no-such-disk is not \
               mounted — mount /Volumes/no-such-disk (diskutil mount no-such-disk), then retry; kinhin will not use the \
               internal disk instead";
    assert_eq!(error, why);
    assert_eq!(away.lines(), [LIST]);
}

/// For the fleet, which then starts none.
#[tokio::test]
async fn a_missing_image_of_the_fleet_is_named() {
    let mac = Mac::new();
    let names = |images: &[&str]| images.iter().map(|image| (*image).to_owned()).collect::<Vec<_>>();
    let missing = async |images: &[&str]| {
        let missing = mac.runtime().vm_images_missing(&names(images)).await;
        missing.unwrap().into_iter().collect::<Vec<_>>()
    };
    assert_eq!(missing(&["tahoe-base", "mine", "ghcr.io/a/b"]).await, ["mine"]);
    let there: [&[&str]; 3] = [&["tahoe-base"], &["ghcr.io/a/b"], &[]];
    for there in there {
        assert_eq!(missing(there).await, [""; 0], "{there:?}");
    }
    let broken = Mac::new();
    broken.tool().always("", failure("Error: no"));
    assert!(broken.runtime().vm_images_missing(&names(&["mine"])).await.is_err());
}

/// So that a VM from before is not used after its image was made again.
#[tokio::test]
async fn an_image_that_was_made_again_has_another_version() {
    let mut mac = Mac::new();
    let usual = mac.bench.host.home.join(".tart");
    let moved = mac.bench.disk.path().join("moved");
    for (home, setting) in [(usual, None), (moved.clone(), Some(moved))] {
        mac.settings.tart_home = setting;
        assert_eq!(mac.runtime().vm_image_version("xcode").await, None);
        let folder = home.join("vms/xcode");
        std::fs::create_dir_all(&folder).unwrap();
        for text in [r#"{"macAddress":"a"}"#, r#"{"macAddress":"b"}"#] {
            std::fs::write(folder.join("config.json"), text).unwrap();
            assert_eq!(mac.runtime().vm_image_version("xcode").await.as_deref(), Some(text));
        }
    }
}
