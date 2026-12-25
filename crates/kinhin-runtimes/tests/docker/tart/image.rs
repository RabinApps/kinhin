//! What making an image takes: `ImagePreparerTests`, `ImagePreparerCancellationTests`, `ImageSwapGateTests`,
//! `GuestSSHKeyTests` and `TartLinuxVMCreatorTests`.

use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_core::clock::SystemClock;
use kinhin_domain::{InstanceId, IsolationMode, Runtime, RuntimeError};
use kinhin_runtimes::{Error, SwapGate, TartImage, TartRuntime, VmSource};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use super::{HOST_KEY, IMAGE, Mac, PUBLIC_KEY, Run, provision};
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route};

const SCRATCH: &str = "kinhin-prepare-tmp-1";
const PREVIOUS: &str = "tahoe-base-kinhin-previous";

fn scratch() -> InstanceId {
    id(SCRATCH)
}

fn token() -> CancellationToken {
    CancellationToken::new()
}

/// A scratch VM that runs, and its address and what its key ran into.
async fn started(runtime: &TartRuntime) -> Result<(String, Option<String>), RuntimeError> {
    let work = runtime.image_work()?;
    work.start("ghcr.io/x/base:latest", &scratch(), None, &token()).await?;
    work.connect(&scratch(), &token()).await
}

fn keys(mac: &Mac) -> PathBuf {
    mac.bench.host.home.join(".tart/ssh")
}

#[tokio::test(start_paused = true)]
async fn a_scratch_vm_trusts_kinhin_and_no_password_before_anything_connects() {
    let mut mac = Mac::new();
    mac.settings.softnet = true;
    mac.settings.disk_gb = Some(80);
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    work.pull("ghcr.io/x/base:latest", &SystemClock::new(), &token())
        .await
        .unwrap();
    let ended: u64 = fs::read_to_string(mac.state("tart-last-pull"))
        .unwrap()
        .parse()
        .unwrap();
    assert!(ended > 1_700_000_000, "{ended}");
    work.start("ghcr.io/x/base:latest", &scratch(), None, &token())
        .await
        .unwrap();
    let connected = work.connect(&scratch(), &token()).await.unwrap();
    assert_eq!(connected, ("192.168.64.3".to_owned(), None));
    // Where nothing is started with the options of a sealed VM: this one downloads what goes into the image.
    let run = "--no-graphics --no-clipboard --no-audio --net-softnet";
    assert_eq!(mac.started()[0].arguments.join(" "), format!("run {run} {SCRATCH}"));
    let file = keys(&mac).join("id_ed25519");
    assert_eq!(
        mac.lines(),
        [
            "pull ghcr.io/x/base:latest".to_owned(),
            format!("clone ghcr.io/x/base:latest {SCRATCH}"),
            format!("set {SCRATCH} --cpu 4 --memory 8192"),
            "list --format json".to_owned(),
            format!("set {SCRATCH} --disk-size 80"),
            "run --help".to_owned(),
            format!("ip --wait 5 {SCRATCH}"),
            format!("exec {SCRATCH} bash -c"),
            format!("exec {SCRATCH} bash -c"),
            format!("exec {SCRATCH} bash -c"),
        ]
    );
    let calls = mac.tool().calls();
    let made = calls.iter().find(|call| call.program == "/usr/bin/ssh-keygen").unwrap();
    let options = [
        "-q",
        "-t",
        "ed25519",
        "-N",
        "",
        "-C",
        "kinhin-guest",
        "-f",
        file.to_str().unwrap(),
    ];
    assert_eq!(made.arguments, options);
    let scripts: Vec<_> = calls.iter().filter_map(|call| call.arguments.get(4)).collect();
    let scripts: Vec<_> = scripts.into_iter().filter(|script| script.contains('\n')).collect();
    assert!(
        scripts[0].contains(&format!("grep -qxF '{PUBLIC_KEY}'")),
        "{}",
        scripts[0]
    );
    assert!(scripts[1].contains("PasswordAuthentication no"), "{}", scripts[1]);
    assert!(scripts[2].contains("ssh-keygen -A"), "{}", scripts[2]);
    let pin = fs::read_to_string(mac.pin(SCRATCH)).unwrap();
    assert_eq!(pin, format!("{SCRATCH} {HOST_KEY}\n"));
    // It leaves nothing behind.
    runtime.teardown(&scratch()).await.unwrap();
    assert_eq!(mac.tool().containers(), [IMAGE]);
    assert!(!mac.pin(SCRATCH).exists() && !mac.state("tart-runs").join(format!("{SCRATCH}.log")).exists());
}

// GuestSSHKeyTests.testAnExistingKeyIsReusedWithoutRunningAnything
#[tokio::test(start_paused = true)]
async fn a_key_that_is_there_is_used_and_never_changed() {
    for (name, public, asked) in [("id_ed25519", Some(PUBLIC_KEY), 0), ("id_rsa", None, 1)] {
        let mac = Mac::new();
        fs::create_dir_all(keys(&mac)).unwrap();
        fs::write(keys(&mac).join(name), "mine").unwrap();
        if let Some(text) = public {
            fs::write(keys(&mac).join(format!("{name}.pub")), text).unwrap();
        }
        started(&mac.runtime()).await.unwrap();
        assert_eq!(fs::read_to_string(keys(&mac).join(name)).unwrap(), "mine");
        let calls = mac.tool().calls();
        let keygen: Vec<_> = calls
            .iter()
            .filter(|call| call.program.ends_with("ssh-keygen"))
            .collect();
        assert_eq!(keygen.len(), asked);
        assert!(keygen.iter().all(|call| call.arguments[0] == "-y"));
    }
}

#[tokio::test(start_paused = true)]
async fn without_a_usable_key_there_is_no_image() {
    let mac = Mac::new();
    fs::create_dir_all(keys(&mac)).unwrap();
    fs::write(keys(&mac).join("id_ed25519"), "mine").unwrap();
    let public = keys(&mac).join("id_ed25519.pub");
    fs::write(&public, "ssh-ed25519 AAAA'; rm -rf / #").unwrap();
    let error = started(&mac.runtime()).await.unwrap_err();
    let text = "the SSH key for VMs in ~/.tart/ssh cannot be used: it is not a single ssh-ed25519 or ssh-rsa line";
    assert_eq!(error.to_string(), text);
    fs::remove_file(&public).unwrap();
    fs::create_dir(&public).unwrap();
    let error = started(&mac.runtime()).await.unwrap_err();
    assert!(error.to_string().starts_with("the SSH key for VMs"), "{error}");
    fs::remove_dir(&public).unwrap();
    mac.tool().always("-y -f", failure("incorrect passphrase"));
    let error = started(&mac.runtime()).await.unwrap_err();
    assert!(error.to_string().contains("incorrect passphrase"), "{error}");

    let mac = Mac::new();
    mac.tool().always("-t ed25519", failure("disk full"));
    let error = started(&mac.runtime()).await.unwrap_err();
    assert!(error.to_string().contains("disk full"), "{error}");
    let mac = Mac::new();
    fs::create_dir_all(&mac.bench.host.home).unwrap();
    fs::write(mac.bench.host.home.join(".tart"), "").unwrap();
    let error = started(&mac.runtime()).await.unwrap_err();
    assert!(error.to_string().starts_with("the SSH key for VMs"), "{error}");
}

// ImagePreparerTests: the guest agent comes up late, or never
#[tokio::test(start_paused = true)]
async fn the_guest_agent_is_asked_for_a_minute() {
    let mac = Mac::new();
    let late = || Answer::Result(failure("agent not ready"));
    mac.tool().next("authorized_keys", [late(), late()]);
    let (_, problem) = started(&mac.runtime()).await.unwrap();
    assert_eq!(problem, None);

    let mac = Mac::new();
    mac.tool().always("bash -c", failure("no agent"));
    let (address, problem) = started(&mac.runtime()).await.unwrap();
    assert_eq!(address, "192.168.64.3");
    assert!(
        problem.unwrap().contains("no agent"),
        "the reason is kept for the error of SSH"
    );
    // 60 times for the key, and once for the host key.
    assert_eq!(mac.lines().iter().filter(|line| line.starts_with("exec")).count(), 61);
    let logged = mac.bench.logged().join("\n");
    assert!(
        logged.contains("image: could not install the guest SSH key: "),
        "{logged}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_vm_that_keeps_its_passwords_for_now_is_noted() {
    let mac = Mac::new();
    mac.tool().always("000-kinhin-hardening", failure("no sshd"));
    started(&mac.runtime()).await.unwrap();
    let logged = mac.bench.logged().join("\n");
    assert!(
        logged.contains("could not turn off SSH password login through the guest agent"),
        "{logged}"
    );
}

#[tokio::test(start_paused = true)]
async fn each_step_can_be_cancelled() {
    for fragment in [
        "authorized_keys",
        "000-kinhin-hardening",
        "ssh-keygen -A",
        "-t ed25519",
        "ip --wait",
    ] {
        let mac = Mac::new();
        mac.tool().next(fragment, [Answer::Hangs]);
        let runtime = mac.runtime();
        let work = runtime.image_work().unwrap();
        work.start(IMAGE, &scratch(), None, &token()).await.unwrap();
        let (cancel, vm) = (token(), scratch());
        let (connected, ()) = tokio::join!(work.connect(&vm, &cancel), async {
            tokio::time::sleep(Duration::from_secs(3)).await;
            cancel.cancel();
        });
        let error = connected.unwrap_err();
        assert!(matches!(error, RuntimeError::Cancelled), "{fragment}: {error}");
    }
}

// Two VMs with macOS run already: `tart run` says so at once, and nobody waits for an address.
#[tokio::test(start_paused = true)]
async fn a_vm_that_ends_at_once_says_why() {
    let mac = Mac::new();
    mac.plan([Run::Ends(false, "The number of VMs exceeds the system limit")]);
    let error = started(&mac.runtime()).await.unwrap_err();
    let text = "exit status: 1: The number of VMs exceeds the system limit (macOS runs two macOS VMs at a time at most, \
                and those that kinhin did not start count too)";
    assert!(error.to_string().ends_with(text), "{error}");
}

async fn keep(mac: &Mac) -> Result<(), RuntimeError> {
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    mac.tool().put_container(SCRATCH, true);
    work.keep_as(&scratch(), IMAGE).await
}

#[tokio::test]
async fn a_new_image_takes_the_name_of_the_one_before() {
    let mac = Mac::new();
    keep(&mac).await.unwrap();
    assert_eq!(mac.tool().containers(), [IMAGE]);
    let changes: Vec<_> = mac
        .lines()
        .into_iter()
        .filter(|line| !line.starts_with("list"))
        .collect();
    assert_eq!(
        changes,
        [
            format!("stop {SCRATCH}"),
            format!("rename {IMAGE} {PREVIOUS}"),
            format!("rename {SCRATCH} {IMAGE}"),
            format!("delete {PREVIOUS}"),
        ]
    );
    // The first of its name, from a VM that is stopped already.
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    mac.tool().put_container(SCRATCH, false);
    work.keep_as(&scratch(), "other").await.unwrap();
    assert_eq!(mac.tool().containers(), ["other", IMAGE]);
}

// ImagePreparerTests.testFailedCloneAfterDeleteLosesTheImage has no counterpart: here it does not.
#[tokio::test]
async fn an_image_that_cannot_be_replaced_stays() {
    for (fragment, left) in [
        (format!("stop {SCRATCH}"), vec![SCRATCH]),
        (format!("rename {IMAGE} "), vec![SCRATCH, IMAGE]),
        (format!("rename {SCRATCH} "), vec![SCRATCH, IMAGE]),
    ] {
        let mac = Mac::new();
        mac.tool().always(&fragment, failure("disk full"));
        let error = keep(&mac).await.unwrap_err();
        assert!(error.to_string().contains("disk full"), "{fragment}: {error}");
        assert_eq!(mac.tool().containers(), left, "{fragment}");
    }
    // It is only left over.
    let mac = Mac::new();
    mac.tool().always(&format!("delete {PREVIOUS}"), failure("busy"));
    keep(&mac).await.unwrap();
    let logged = mac.bench.logged().join("\n");
    assert!(
        logged.contains("image: removing the image from before failed: "),
        "{logged}"
    );
}

#[tokio::test]
async fn an_image_that_runs_is_neither_replaced_nor_removed() {
    let mac = Mac::new();
    mac.tool().put_container(IMAGE, true);
    let error = keep(&mac).await.unwrap_err();
    assert!(
        matches!(provider(&error), Error::ImageRuns(name) if name == IMAGE),
        "{error}"
    );
    let runtime = mac.runtime();
    let error = runtime.image_work().unwrap().remove(IMAGE).await.unwrap_err();
    assert!(matches!(provider(&error), Error::ImageRuns(_)), "{error}");
    let tart_stop = "the Tart image tahoe-base is running as a VM; stop it first: tart stop tahoe-base";
    assert_eq!(error.to_string(), tart_stop);
}

#[tokio::test]
async fn an_image_is_listed_and_removed() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    mac.tool().put_container("kinhin-a", true);
    let image = |name: &str, is_running| TartImage {
        name: name.to_owned(),
        is_running,
        size_gb: Some(20),
    };
    let images = runtime.images(&token()).await.unwrap();
    assert_eq!(images, [image("kinhin-a", true), image(IMAGE, false)]);
    let work = runtime.image_work().unwrap();
    work.remove("nothing").await.unwrap();
    work.remove(IMAGE).await.unwrap();
    assert!(mac.lines().contains(&format!("delete {IMAGE}")));
}

// ImagePreparerTests.testLeftoverScratchVMsAreSwept
#[tokio::test]
async fn what_a_killed_kinhin_left_is_cleaned_up() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    // One image was being replaced when kinhin was killed, another one had just been, and two names are not ours.
    for (name, runs) in [
        ("mine-kinhin-previous", false),
        (PREVIOUS, false),
        (SCRATCH, true),
        ("kinhin-prepare-tmp-a b", false),
        ("kinhin-1700000000-0a1b2c3d", true),
    ] {
        mac.tool().put_container(name, runs);
    }
    runtime.image_work().unwrap().sweep().await.unwrap();
    let left = ["kinhin-1700000000-0a1b2c3d", "kinhin-prepare-tmp-a b", "mine", IMAGE];
    assert_eq!(mac.tool().containers(), left);

    mac.tool().put_container(PREVIOUS, false);
    mac.tool().put_container(SCRATCH, false);
    mac.tool().always("delete", failure("busy"));
    runtime.image_work().unwrap().sweep().await.unwrap();
    let logged = mac.bench.logged().join("\n");
    for text in [
        "removing a replaced image failed: ",
        "removing a leftover scratch VM failed: ",
    ] {
        assert!(logged.contains(text), "{logged}");
    }
    mac.tool().always("list", failure("broken"));
    assert!(runtime.image_work().unwrap().sweep().await.is_err());
}

#[tokio::test]
async fn only_one_can_make_images() {
    let mac = Mac::new();
    let (runtime, other) = (mac.runtime(), mac.runtime());
    let work = runtime.image_work().unwrap();
    let error = other.image_work().err().unwrap();
    assert!(matches!(provider(&error), Error::ImageWorkHeld), "{error}");
    drop(work);
    assert!(other.image_work().is_ok());
    mac.bench.files.fail(Call::Open, 1, ErrorKind::PermissionDenied);
    let error = other.image_work().err().unwrap();
    assert!(matches!(provider(&error), Error::ImageWorkLock(_)), "{error}");
    fs::remove_dir_all(&mac.settings.state).unwrap();
    fs::write(&mac.settings.state, "").unwrap();
    let error = other.image_work().err().unwrap();
    assert!(
        error.to_string().starts_with("the lock for making Tart images"),
        "{error}"
    );
}

#[tokio::test]
async fn a_pull_that_fails_is_noted_as_one_that_was() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    mac.tool().always("pull", failure("no such image"));
    let error = work
        .pull("ghcr.io/x/y:1", &SystemClock::new(), &token())
        .await
        .unwrap_err();
    assert!(error.to_string().contains("no such image"), "{error}");
    assert!(mac.state("tart-last-pull").exists());
    mac.bench.files.fail(Call::Rename, 1, ErrorKind::StorageFull);
    assert!(work.pull("ghcr.io/x/y:1", &SystemClock::new(), &token()).await.is_err());
    let logged = mac.bench.logged().join("\n");
    assert!(
        logged.contains("image: noting the time of the pull failed: "),
        "{logged}"
    );
}

// ImageSwapGateTests.testASpawnWaitsForTheSwap
#[tokio::test]
async fn a_vm_is_not_cloned_while_its_image_is_replaced() {
    let mac = Mac::new();
    let gate = SwapGate::default();
    let maker = mac.runtime().with_swaps(gate.clone());
    let fleet = mac.runtime().with_swaps(gate);
    mac.tool().put_container(SCRATCH, true);
    mac.tool().next(&format!("rename {SCRATCH} "), [Answer::Waits]);
    let work = maker.image_work().unwrap();
    let (vm, shared) = (scratch(), route(IsolationMode::Shared));
    let release = async {
        while !mac.lines().contains(&format!("rename {SCRATCH} {IMAGE}")) {
            tokio::task::yield_now().await;
        }
        mac.tool().release();
    };
    let (kept, cloned, ()) = tokio::join!(biased; work.keep_as(&vm, IMAGE), async {
        // The stop comes first, before the gate is closed.
        while !mac.lines().iter().any(|line| line.starts_with("rename")) {
            tokio::task::yield_now().await;
        }
        provision(&fleet, "kinhin-a", &shared).await
    }, release);
    kept.unwrap();
    cloned.unwrap();
    let lines = mac.lines();
    let place = |start: &str| lines.iter().position(|line| line.starts_with(start)).unwrap();
    assert!(
        place(&format!("rename {SCRATCH}")) < place(&format!("clone {IMAGE}")),
        "{lines:?}"
    );
}

// TartLinuxVMCreatorTests
#[tokio::test]
async fn a_linux_vm_is_made_from_an_image_or_an_installer() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let image = VmSource::Image("ghcr.io/x/ubuntu:latest");
    runtime.create_linux_vm("mine", image, &token()).await.unwrap();
    let installer = VmSource::Installer(Path::new("/isos/debian 13.iso"));
    runtime.create_linux_vm("other", installer, &token()).await.unwrap();
    let lines: Vec<_> = mac
        .lines()
        .into_iter()
        .filter(|line| !line.starts_with("list"))
        .collect();
    assert_eq!(
        lines,
        [
            "clone ghcr.io/x/ubuntu:latest mine",
            "create --linux other",
            "run --help",
            "run --no-clipboard --no-audio --disk /isos/debian 13.iso:ro other",
        ]
    );
    let error = runtime.create_linux_vm("mine", image, &token()).await.unwrap_err();
    assert!(
        matches!(provider(&error), Error::VmExists(name) if name == "mine"),
        "{error}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_linux_vm_that_never_ran_is_removed_and_one_that_did_is_not() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let installer = VmSource::Installer(Path::new("/isos/debian.iso"));
    let run = "run --no-clipboard";
    mac.tool()
        .next(run, [Answer::Result(failure("bad disk")), Answer::Hangs]);
    let error = runtime.create_linux_vm("mine", installer, &token()).await.unwrap_err();
    assert!(error.to_string().contains("bad disk"), "{error}");
    assert_eq!(mac.tool().containers(), [IMAGE]);

    let cancel = token();
    let (made, ()) = tokio::join!(runtime.create_linux_vm("mine", installer, &cancel), async {
        tokio::time::sleep(Duration::from_mins(20)).await;
        cancel.cancel();
    });
    assert!(matches!(made, Err(RuntimeError::Cancelled)));
    assert_eq!(mac.tool().containers(), ["mine", IMAGE]);

    mac.tool().always("run --help", ok("--no-audio --no-clipboard"));
    mac.tool().always("create", failure("no space"));
    let error = runtime.create_linux_vm("third", installer, &token()).await.unwrap_err();
    assert!(error.to_string().contains("no space"), "{error}");
}

/// Whoever installs the system could not let kinhin in.
#[tokio::test]
async fn no_vm_is_made_without_a_key_for_it() {
    let mac = Mac::new();
    fs::create_dir_all(keys(&mac)).unwrap();
    fs::write(keys(&mac).join("id_ed25519"), "mine").unwrap();
    mac.tool().next("-y -f", [Answer::Result(failure("not a key"))]);
    let installer = VmSource::Installer(Path::new("/isos/debian.iso"));
    let error = mac
        .runtime()
        .create_linux_vm("mine", installer, &token())
        .await
        .unwrap_err();
    assert!(error.to_string().contains("not a key"), "{error}");
    assert_eq!(mac.tool().containers(), [IMAGE]);
}

#[tokio::test]
async fn no_image_is_made_without_tart_or_the_disk_it_is_on() {
    let mut mac = Mac::new();
    mac.settings.tart_home = Some("/Volumes/kinhin-test-away/tart".into());
    let runtime = mac.runtime();
    let error = runtime.image_work().err().unwrap();
    assert!(matches!(provider(&error), Error::TartHomeAway(_)), "{error}");
    let image = VmSource::Image("x/y");
    assert!(runtime.create_linux_vm("mine", image, &token()).await.is_err());
    mac.settings.tart_home = None;
    mac.settings.binary = Some("/nowhere/tart".into());
    assert!(mac.runtime().image_work().is_err());
    assert!(mac.runtime().create_linux_vm("mine", image, &token()).await.is_err());
}

#[tokio::test(start_paused = true)]
async fn a_scratch_vm_that_does_not_start_is_an_error() {
    for (fragment, text) in [("clone", "no space"), ("--cpu", "no such VM")] {
        let mac = Mac::new();
        mac.tool().always(fragment, failure(text));
        let error = started(&mac.runtime()).await.unwrap_err();
        assert!(error.to_string().contains(text), "{error}");
    }
    let mut mac = Mac::new();
    mac.settings.softnet = true;
    mac.bench.host.path = None;
    let error = started(&mac.runtime()).await.unwrap_err();
    assert!(matches!(provider(&error), Error::SoftnetMissing(_)), "{error}");
}

#[tokio::test(start_paused = true)]
async fn a_bake_that_ends_while_the_agent_is_silent_waits_no_longer() {
    let mac = Mac::new();
    mac.tool().always("authorized_keys", failure("no agent"));
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    work.start(IMAGE, &scratch(), None, &token()).await.unwrap();
    let (cancel, vm) = (token(), scratch());
    let (connected, ()) = tokio::join!(work.connect(&vm, &cancel), async {
        // Between two of its attempts.
        tokio::time::sleep(Duration::from_millis(2500)).await;
        cancel.cancel();
    });
    assert!(matches!(connected, Err(RuntimeError::Cancelled)));
}

#[tokio::test]
async fn a_tart_that_answers_nothing_changes_nothing() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    mac.tool().put_container(SCRATCH, true);
    mac.tool().next("stop", [Answer::Missing]);
    assert!(work.keep_as(&scratch(), IMAGE).await.is_err());
    mac.tool().always("list", failure("broken"));
    assert!(work.keep_as(&scratch(), IMAGE).await.is_err());
    assert!(work.remove(IMAGE).await.is_err());
    assert!(runtime.images(&token()).await.is_err());
    let image = VmSource::Image("ghcr.io/x/ubuntu:latest");
    assert!(runtime.create_linux_vm("mine", image, &token()).await.is_err());
    let lines = mac.lines();
    assert!(
        lines
            .iter()
            .all(|line| line.starts_with("stop") || line.starts_with("list")),
        "{lines:?}"
    );
}

#[tokio::test(start_paused = true)]
async fn asking_for_a_key_or_the_options_of_tart_can_be_cancelled() {
    let cancelled = CancellationToken::new();
    cancelled.cancel();
    let mac = Mac::new();
    fs::create_dir_all(keys(&mac)).unwrap();
    fs::write(keys(&mac).join("id_ed25519"), "mine").unwrap();
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    mac.tool().next("-y -f", [Answer::Hangs]);
    let connected = work.connect(&scratch(), &cancelled).await;
    assert!(matches!(connected, Err(RuntimeError::Cancelled)));

    mac.tool().next("run --help", [Answer::Hangs]);
    let (cancel, installer) = (token(), VmSource::Installer(Path::new("/isos/debian.iso")));
    let (made, ()) = tokio::join!(runtime.create_linux_vm("mine", installer, &cancel), async {
        tokio::time::sleep(Duration::from_secs(1)).await;
        cancel.cancel();
    });
    assert!(matches!(made, Err(RuntimeError::Cancelled)));
    assert_eq!(mac.tool().containers(), [IMAGE]);
}

#[tokio::test]
async fn a_vm_that_nobody_wants_does_not_wait_for_its_image() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let cancelled = CancellationToken::new();
    cancelled.cancel();
    let shared = route(IsolationMode::Shared);
    let made = runtime.provision(&id("kinhin-a"), &shared, &cancelled).await;
    assert!(matches!(made, Err(RuntimeError::Cancelled)));
    // The image is not on the first list, and then Tart breaks.
    mac.tool()
        .next("list", [Answer::Result(ok("[]")), Answer::Result(failure("broken"))]);
    let error = provision(&runtime, "kinhin-a", &shared).await.unwrap_err();
    assert!(error.to_string().starts_with("tart list"), "{error}");
    mac.tool()
        .next("list", [Answer::Result(ok("[]")), Answer::Result(failure("broken"))]);
    let error = mac.runtime().missing_images(&[IMAGE]).await.unwrap_err();
    assert!(error.to_string().starts_with("tart list"), "{error}");
}
