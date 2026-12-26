//! Making a base disk, over a scripted PowerShell. No real Windows was unpacked.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, RuntimeError};
use kinhin_runtimes::{Error, NewDisk};
use kinhin_testkit::os::FaultyOs;
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use super::{Pc, answer, now, script_of};
use crate::fake::{Answer, failure, ok};
use crate::provider;

fn order() -> NewDisk {
    NewDisk {
        installer: PathBuf::from("windows.iso"),
        edition: Some("Windows 11 Pro".to_owned()),
        disk_gb: 128,
        script: Some("choco install git".to_owned()),
    }
}

async fn make(pc: &Pc, cancel: &CancellationToken) -> Result<(), RuntimeError> {
    pc.machines().make_disk(&order(), now(), cancel).await
}

/// The scripts that ran in the VM.
fn steps(pc: &Pc) -> Vec<String> {
    let requests = pc.requests();
    let runs = requests.iter().filter(|(verb, _)| *verb == "run");
    runs.map(|(_, request)| script_of(request)).collect()
}

#[tokio::test]
async fn a_disk_is_made_beside_its_place_and_moves_there_last() {
    let pc = Pc::new();
    make(&pc, &CancellationToken::new()).await.unwrap();
    let verbs = [
        "clear",
        "unpack",
        "provision",
        "run",
        "run",
        "run",
        "run",
        "run",
        "list",
        "finish",
        "clear",
    ];
    assert_eq!(pc.verbs(), verbs);
    let requests = pc.requests();
    let folder = PathBuf::from("base disk.vhdx.kinhin-building");
    for (verb, request) in &requests {
        assert_eq!(
            request["image"],
            json!(folder.join("windows.vhdx").to_string_lossy()),
            "{verb}"
        );
        assert_eq!(request["machines"], json!(folder.join("machines").to_string_lossy()));
    }
    let of = |verb: &str| &requests.iter().find(|(found, _)| *found == verb).unwrap().1;
    let unpack = of("unpack");
    assert_eq!(
        [&unpack["iso"], &unpack["edition"], &unpack["user"], &unpack["password"]],
        ["windows.iso", "Windows 11 Pro", "kinhin", super::PASSWORD]
    );
    assert_eq!(unpack["disk_gb"], 128);
    assert!(unpack["answers"].as_str().unwrap().contains("<Name>{{user}}</Name>"));
    assert_eq!(of("provision")["strict"], false);
    assert_eq!(of("finish")["target"], "base disk.vhdx");

    let steps = steps(&pc);
    assert_eq!(steps[0], "exit 0");
    assert!(steps[1].contains("OOBEInProgress"));
    assert_eq!(steps[2], kinhin_bootstrap::windows_image::github_agent_script());
    assert_eq!(&steps[3..], ["choco install git", "shutdown.exe /s /t 5"]);
    assert_eq!(pc.bench.docker.containers(), [""; 0]);
}

#[tokio::test]
async fn a_disk_that_is_there_is_never_replaced() {
    let mut pc = Pc::new();
    let files = FaultyOs::new();
    files.serve_below(pc.bench.disk.path());
    pc.settings.image = pc.bench.disk.path().join("base.vhdx");
    std::fs::write(&pc.settings.image, "windows").unwrap();
    let error = make(&pc, &CancellationToken::new()).await.unwrap_err();
    assert!(matches!(provider(&error), Error::DiskExists(_)));
    assert!(pc.requests().is_empty());
}

#[tokio::test]
async fn what_fails_leaves_nothing_and_says_why() {
    let error = async |pc: &Pc| make(pc, &CancellationToken::new()).await.unwrap_err().to_string();

    let pc = Pc::new();
    let no_edition = Answer::Result(failure("the installer has several editions"));
    pc.bench.docker.next("-Command", [Answer::Result(ok("")), no_edition]);
    assert_eq!(
        error(&pc).await,
        "hyper-v: unpacking Windows failed: the installer has several editions"
    );
    assert_eq!(pc.verbs(), ["clear", "unpack", "clear"]);

    let ran = |exit_code: i32, stderr: &str| {
        Answer::Result(answer(
            &json!({ "exit_code": exit_code, "stdout": "out", "stderr": stderr }),
        ))
    };
    let done = || Answer::Result(ok(""));
    let pc = Pc::new();
    let answers = [done(), done(), done(), ran(0, ""), ran(0, ""), ran(1, "no network")];
    pc.bench.docker.next("-Command", answers);
    assert_eq!(
        error(&pc).await,
        "making the disk failed while installing GitHub's runner: out\nno network"
    );
    assert_eq!(pc.verbs().last(), Some(&"clear"));

    // The first try to clear up comes before anything else.
    let pc = Pc::new();
    pc.bench.docker.always("-Command", failure("the disk is in use"));
    assert!(
        error(&pc)
            .await
            .starts_with("hyper-v: removing what is left of making a disk")
    );
    assert_eq!(pc.verbs(), ["clear"]);

    let mut pc = Pc::new();
    pc.settings.guest.password = std::sync::Arc::new(|| Ok(None));
    assert!(error(&pc).await.contains("kinhin auth set --hyperv"));
    assert_eq!(pc.verbs(), ["clear", "clear"]);
}

/// Whichever command fails, the ones after it do not run, and what is there goes.
#[tokio::test]
async fn every_step_has_to_work() {
    let ran = || Answer::Result(answer(&json!({ "exit_code": 0, "stdout": "", "stderr": "" })));
    let done = || Answer::Result(ok(""));
    let steps = || [done(), done(), done(), ran(), ran(), ran(), ran(), ran()];
    // The fourth is the wait for Windows, which tries again.
    for broken in [2, 4, 5, 6, 7, 8] {
        let pc = Pc::new();
        let first = steps().into_iter().take(broken);
        pc.bench
            .docker
            .next("-Command", first.chain([Answer::Result(failure("no luck"))]));
        let error = make(&pc, &CancellationToken::new()).await.unwrap_err();
        assert!(error.to_string().ends_with("no luck"), "{broken}: {error}");
        assert_eq!(pc.verbs().len(), broken + 2, "{broken}");
        assert_eq!(pc.verbs().last(), Some(&"clear"));
    }
}

#[tokio::test]
async fn a_windows_that_ends_at_its_first_start_makes_no_disk() {
    let pc = Pc::new();
    let done = || Answer::Result(ok(""));
    let nothing = Answer::Result(answer(&json!({ "machines": [], "folders": [] })));
    let answers = [done(), done(), done(), Answer::Result(failure("not up yet")), nothing];
    pc.bench.docker.next("-Command", answers);
    let error = make(&pc, &CancellationToken::new()).await.unwrap_err();
    assert!(matches!(provider(&error), Error::EndedAtStart(_)));
}

/// Up to the wait for the end, with a VM that goes on.
fn endless() -> Pc {
    let pc = Pc::new();
    let ran = || Answer::Result(answer(&json!({ "exit_code": 0, "stdout": "", "stderr": "" })));
    let done = || Answer::Result(ok(""));
    let running: Value = json!({
        "machines": [{ "name": vm_name(), "state": "Running", "strict": false }], "folders": [],
    });
    let first = [done(), done(), done(), ran(), ran(), ran(), ran(), ran()];
    let lists = (0..500).map(|_| Answer::Result(answer(&running)));
    pc.bench.docker.next("-Command", first.into_iter().chain(lists));
    pc
}

/// The name of the VM that a disk is made in.
pub fn vm_name() -> String {
    InstanceNaming::default().mint(now(), 0).to_string()
}

#[tokio::test(start_paused = true)]
async fn a_windows_that_does_not_shut_down_is_given_up() {
    let error = make(&endless(), &CancellationToken::new()).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "making the disk failed while shutting Windows down: it still runs"
    );
}

#[tokio::test(start_paused = true)]
async fn making_a_disk_can_be_cancelled() {
    let (pc, cancel) = (endless(), CancellationToken::new());
    let (made, ()) = tokio::join!(make(&pc, &cancel), async {
        tokio::time::sleep(Duration::from_secs(30)).await;
        cancel.cancel();
    });
    assert!(matches!(made, Err(RuntimeError::Cancelled)));
}
