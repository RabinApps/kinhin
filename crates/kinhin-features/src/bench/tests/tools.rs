//! The suite of tools.

use kinhin_config::ToolchainPlatform::Linux;
use kinhin_domain::RuntimeId::{Docker, Tart};
use kinhin_domain::bench::{BenchmarkOutcome as Outcome, ToolchainBenchRow};
use kinhin_images::RunningGuest;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use super::super::samples::{Rig, answer, sent};
use super::super::toolchain_plan::plan;
use super::super::{BenchError, scripts};

fn rig(tools: &[&str]) -> Rig {
    let mut rig = Rig::new(true).only(&["toolchains"], &[Docker]);
    rig.options.toolchains = tools.iter().map(|tool| (*tool).to_owned()).collect();
    rig
}

fn check(tool: &'static str) -> String {
    let check = plan(tool, RunningGuest::Container).unwrap().installation.check;
    sent(Linux, &format!("{{ {check}; }} >/dev/null"))
}

fn install(tool: &'static str) -> String {
    sent(Linux, &plan(tool, RunningGuest::Container).unwrap().installation.script)
}

async fn rows(rig: &Rig) -> Vec<ToolchainBenchRow> {
    let suite = rig.first().await;
    assert!(rig.is_clean());
    suite.toolchains.unwrap()
}

fn times(row: &ToolchainBenchRow) -> [Option<f64>; 3] {
    [row.install_ms, row.verify_ms, row.workload_ms]
}

// ToolchainBenchTests: a quick run verifies and works, and does not install.
#[tokio::test(start_paused = true)]
async fn a_quick_run_uses_what_the_image_has() {
    let rig = rig(&["jq", "node", "gh", "lua"]);
    let docker = &rig.guests.docker;
    docker.respond_to(check("node"), answer(127, "not found"));
    let packages = scripts::guest_packages(&["build-essential", "libreadline-dev"], false);
    docker.respond_to(sent(Linux, &packages), answer(100, "apt is locked"));
    let rows = rows(&rig).await;
    let of = |tool: &str| rows.iter().find(|row| row.tool == tool).unwrap();
    assert_eq!(times(of("jq")), [None, Some(10.0), Some(10.0)]);
    assert_eq!(
        (of("jq").platform.as_str(), of("jq").runtime.as_str()),
        ("linux", "docker")
    );
    let why = "not installed in this image (a thorough run times the install)";
    assert_eq!(
        (&of("node").status, of("node").skip_reason.as_deref()),
        (&Outcome::Skipped, Some(why))
    );
    let github = of("gh");
    assert_eq!(
        (github.note.as_deref(), github.workload.as_deref()),
        (Some("verify only"), None)
    );
    assert_eq!(
        github.skip_reason.as_deref(),
        Some("every gh command talks to github.com")
    );
    let why = "benchmark step 'guest packages' failed: apt is locked";
    assert_eq!(
        (&of("lua").status, of("lua").note.as_deref()),
        (&Outcome::Failed, Some(why))
    );
    // One guest is enough where nothing is installed.
    assert_eq!(docker.control().count(RuntimeOperation::Provision), 1);
}

#[tokio::test(start_paused = true)]
async fn a_workload_can_fail_or_not_be_possible() {
    let rig = rig(&["jq", "node"]);
    let workload = |id| match plan(id, RunningGuest::Container).unwrap().workload {
        super::super::workloads::Workload::Script { script, .. } => sent(Linux, &script),
        super::super::workloads::Workload::Nothing(why) => why,
    };
    rig.guests.docker.respond_to(workload("jq"), answer(1, "boom"));
    rig.guests
        .docker
        .respond_once_to(workload("node"), answer(77, "needs AVX\n"));
    rig.guests.docker.respond_to(workload("node"), answer(77, ""));
    let mut found = rows(&rig).await;
    found.sort_by(|a, b| a.tool.cmp(&b.tool));
    assert_eq!(
        (&found[0].status, found[0].note.as_deref()),
        (&Outcome::Failed, Some("workload failed: boom"))
    );
    assert_eq!(
        (&found[1].status, found[1].skip_reason.as_deref()),
        (&Outcome::Ran, Some("needs AVX"))
    );
    assert_eq!(found[1].workload, None);
    let again = rows(&rig).await;
    let node = again.iter().find(|row| row.tool == "node").unwrap();
    assert_eq!(node.skip_reason.as_deref(), Some("workload skipped"));
    assert_eq!(workload("gh"), "every gh command talks to github.com");
}

// ToolchainBenchTests: a thorough run installs in fresh guests, requirements first and untimed.
#[tokio::test(start_paused = true)]
async fn a_thorough_run_installs_in_a_guest_that_has_nothing() {
    let rig = rig(&["typescript", "jq", "gh"]).thorough();
    let docker = &rig.guests.docker;
    for tool in ["typescript", "node", "jq"] {
        docker.respond_once_to(check(tool), answer(127, ""));
    }
    let rows = rows(&rig).await;
    let of = |tool: &str| rows.iter().find(|row| row.tool == tool).unwrap();
    assert_eq!(times(of("jq")), [Some(10.0), Some(10.0), Some(10.0)]);
    assert_eq!(times(of("typescript")), [Some(10.0), Some(10.0), Some(10.0)]);
    assert_eq!(of("gh").note.as_deref(), Some("preinstalled; verify only"));
    let scripts = docker.scripts();
    let position = |script: &str| scripts.iter().position(|sent| sent == script).unwrap();
    assert!(position(&install("node")) < position(&install("typescript")));
    assert_eq!(docker.control().count(RuntimeOperation::Provision), 3);
}

#[tokio::test(start_paused = true)]
async fn a_vm_serves_all_tools_of_a_category() {
    let mut rig = rig(&["node", "typescript", "eslint", "fastlane"]).thorough();
    rig.options.runtimes = Some(vec!["tart".to_owned().into()]);
    let rows = rows(&rig).await;
    assert!(rows.iter().all(|row| row.status == Outcome::Ran), "{rows:?}");
    assert_eq!(rig.guests.tart.control().count(RuntimeOperation::Provision), 3);
    let ruby = "mise which 'ruby' >/dev/null 2>&1 || mise use --global 'ruby'@latest";
    assert!(
        rig.guests
            .tart
            .scripts()
            .contains(&sent(kinhin_config::ToolchainPlatform::MacOs, ruby))
    );
}

#[tokio::test(start_paused = true)]
async fn an_install_that_fails_says_why() {
    let rig = rig(&["jq"]).thorough();
    let docker = &rig.guests.docker;
    docker.respond_to(check("jq"), answer(127, "gone"));
    let row = rows(&rig).await.remove(0);
    assert_eq!(
        (row.status, row.note.as_deref()),
        (Outcome::Failed, Some("verify failed after install: gone"))
    );
    docker.respond_once_to(install("jq"), answer(1, "404"));
    let row = rows(&rig).await.remove(0);
    assert_eq!(row.note.as_deref(), Some("install failed: 404"));
    for (free, status) in [
        ("1048576\n", Outcome::Skipped),
        ("99999999\n", Outcome::Failed),
        ("?", Outcome::Failed),
    ] {
        docker.respond_once_to(install("jq"), answer(1, "No space left on device"));
        docker.respond_once_to(sent(Linux, scripts::FREE_DISK), answer(0, free));
        let row = rows(&rig).await.remove(0);
        assert_eq!(row.status, status, "{free}");
        if status == Outcome::Skipped {
            let why = "the guest has only 1.0 GB free; free disk space and re-run";
            assert_eq!(row.skip_reason.as_deref(), Some(why));
        }
    }
    let rig = super::tools::rig(&["typescript"]).thorough();
    rig.guests.docker.respond_to(check("node"), answer(127, ""));
    rig.guests.docker.respond_to(install("node"), answer(1, "offline"));
    let row = rows(&rig).await.remove(0);
    assert_eq!(
        row.note.as_deref(),
        Some("benchmark step 'prerequisite node' failed: offline")
    );
}

#[tokio::test(start_paused = true)]
async fn a_guest_that_cannot_be_made_again_fails_only_its_tool() {
    let rig = rig(&["jq", "gh", "node"]).thorough();
    let control = rig.guests.docker.control();
    let mut parked = control.park_next(RuntimeOperation::Teardown);
    let failing = async {
        parked.reached().await;
        control.fail_next(RuntimeOperation::Provision, || FakeError::new("no room").into());
        parked.release();
    };
    let (rows, ()) = tokio::join!(rows(&rig), failing);
    let status: Vec<_> = rows.iter().map(|row| row.status.clone()).collect();
    assert_eq!(status, [Outcome::Ran, Outcome::Failed, Outcome::Ran]);
    assert_eq!(rows[1].note.as_deref(), Some("could not boot a fresh guest: no room"));
}

#[tokio::test(start_paused = true)]
async fn a_cancel_between_two_guests_ends_the_run() {
    let rig = rig(&["jq", "gh"]).thorough();
    let mut parked = rig.guests.docker.control().park_next(RuntimeOperation::Teardown);
    let ending = async {
        parked.reached().await;
        rig.cancel.cancel();
        parked.release();
    };
    let (ended, ()) = tokio::join!(rig.run(), ending);
    assert_eq!(ended, Err(BenchError::Cancelled));
    assert!(rig.is_clean());
}

#[tokio::test(start_paused = true)]
async fn a_stack_that_does_not_exist_there_is_left_out() {
    let rig = rig(&["react-native"]);
    let suite = rig.first().await;
    let why = "no selected toolchain applies to a linux guest";
    assert_eq!(
        (suite.skip_reason.as_deref(), suite.platform.as_deref()),
        (Some(why), Some("linux"))
    );
    let mut rig = super::tools::rig(&["jq"]);
    (rig.options.runtimes, rig.options.include_host) = (None, false);
    let suites = rig.run().await.unwrap().suites;
    let runtimes: Vec<&str> = suites.iter().map(|suite| suite.runtime.as_str()).collect();
    assert_eq!(runtimes, [Tart.as_str(), "appleContainer"]);
}

#[tokio::test(start_paused = true)]
async fn a_vm_with_linux_installs_as_its_user() {
    let mut rig = rig(&["lua"]).thorough();
    rig.options.runtimes = Some(vec!["tart".to_owned().into()]);
    let system = scripts::apart_from_input("uname -s");
    rig.guests.tart.respond_once_to(system, answer(0, "Linux\n"));
    let row = rows(&rig).await.remove(0);
    assert_eq!((row.platform.as_str(), row.status), ("linux", Outcome::Ran));
    let packages = scripts::guest_packages(&["build-essential", "libreadline-dev"], true);
    assert!(packages.contains("sudo apt-get"));
    assert!(rig.guests.tart.scripts().contains(&sent(Linux, &packages)));
}
