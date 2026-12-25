//! What each suite measures where it works.

use kinhin_config::ToolchainPlatform::{Linux, MacOs};
use kinhin_domain::RuntimeId::{AppleContainer, Docker, Host, Tart};
use kinhin_domain::bench::{BenchmarkOutcome as Outcome, BenchmarkReport};
use kinhin_domain::{HostArch, HostOs, HostSandboxMode, IsolationMode};
use kinhin_testkit::command::Reply;
use kinhin_testkit::runtime::RuntimeOperation;

use super::super::samples::{RUN_ID, Rig, answer, config, sent, times};
use super::super::{Reports, has_failures, scripts};

/// The suites with what became of them.
fn outcomes(report: &BenchmarkReport) -> Vec<String> {
    let suites = report.suites.iter();
    let outcomes = suites.map(|suite| {
        let why = suite.skip_reason.as_ref().or(suite.error.as_ref());
        let why = why.map(|why| format!(": {why}")).unwrap_or_default();
        format!("{} {} {}{why}", suite.name, suite.runtime, suite.status.as_str())
    });
    outcomes.collect()
}

// BenchmarkRunnerTests: a run on a machine with Docker only.
#[tokio::test(start_paused = true)]
async fn a_plain_run_measures_what_there_is_and_leaves_only_its_report() {
    let mut rig = Rig::new(false);
    // Without a fleet there is nobody to ask.
    rig.options.confirmed = false;
    let before = rig.bench.clock.awake();
    let report = rig.run().await.unwrap();
    assert_eq!(
        outcomes(&report),
        [
            "boot tart skipped: Tart VMs only run on a Mac",
            "boot appleContainer skipped: Apple containers only run on a Mac",
            "boot docker ran",
            "boot host skipped: needs --include-host (host jobs run unisolated on this machine)",
            "casual docker ran",
            "xcode tart skipped: Tart VMs only run on a Mac",
            "large docker ran",
        ]
    );
    let boot = &report.suites[2];
    assert_eq!(
        times(boot),
        [("start", 10.0), ("exec-ready", 10.0), ("boot-total", 20.0)]
    );
    assert_eq!(boot.platform.as_deref(), Some("linux/arm64"));
    let casual = &report.suites[4];
    let names: Vec<&str> = times(casual).into_iter().map(|(name, _)| name).collect();
    let steps = [
        "file-create",
        "tar-gzip",
        "untar",
        "checksum",
        "git-commit",
        "swift-build",
    ];
    assert_eq!((names[0], &names[1..]), ("exec-overhead", &steps[..]));
    assert_eq!(casual.steps[0].samples, Some(20));
    // 64 MB in 10 ms.
    assert_eq!(casual.steps[1].throughput, Some(64.0 * 1_048_576.0 / 0.01));
    let steps = ["disk-write", "disk-read", "disk-checksum", "cpu-gzip"];
    assert_eq!(times(&report.suites[6]), steps.map(|name| (name, 10.0)));
    assert_eq!(
        (report.setup.runtimes.as_slice(), report.host.os.as_str()),
        (&["docker".to_owned()][..], "Linux 26.1")
    );
    assert!(rig.is_clean());
    // One for the boot suite, and one that the others share.
    let made = rig.guests.docker.control().subjects(RuntimeOperation::Provision);
    assert_eq!(made, ["kinhin-bench-a3f1-1", "kinhin-bench-a3f1-2"]);
    assert_eq!(rig.bench.reports.find(RUN_ID), Ok(report));
    let lines = rig.lines.lock().unwrap();
    assert_eq!(lines.first().map(String::as_str), Some("preflight"));
    assert!(rig.bench.clock.awake() > before);
    assert!(lines.contains(&"casual › docker › git-commit".to_owned()), "{lines:?}");
    assert_eq!(lines.last().map(String::as_str), Some("finished"));
}

#[tokio::test(start_paused = true)]
async fn a_vm_is_timed_phase_by_phase() {
    let rig = Rig::new(true).only(&["boot"], &[Tart]).thorough();
    let boot = rig.first().await;
    let expected = [
        ("clone", 10.0),
        ("boot-to-IP", 10.0),
        ("IP-to-SSH-ready", 10.0),
        ("cold-boot-total", 30.0),
        ("warm-stop", 10.0),
        ("warm-boot", 10.0),
    ];
    assert_eq!(times(&boot), expected);
    assert_eq!(boot.steps[0].samples, Some(3));
    let control = rig.guests.tart.control();
    assert_eq!(control.count(RuntimeOperation::CloneImage), 3);
    assert_eq!(control.count(RuntimeOperation::Provision), 6);
    assert!(rig.is_clean());
}

#[tokio::test(start_paused = true)]
async fn guests_are_as_isolated_as_the_config_wants_its_runners() {
    let mut rig = Rig::new(true).only(&["boot"], &[AppleContainer]);
    let text = "isolation: strict\ncontainer: {image: linux-ci}\nimage: tahoe-base";
    rig.bench.config = config(text, rig.bench.facts);
    let boot = rig.first().await;
    assert_eq!(boot.platform.as_deref(), Some("linux/arm64"));
    let [route] = rig.guests.apple.routes().try_into().unwrap();
    assert_eq!(
        (route.image.as_str(), route.isolation.mode),
        ("linux-ci", IsolationMode::Strict)
    );
}

#[tokio::test(start_paused = true)]
async fn a_thorough_run_shows_what_emulation_costs() {
    let rig = Rig::new(true).only(&["boot"], &[Docker]).thorough();
    rig.commands
        .on("--format", [Reply::says("linux/amd64\n"), Reply::says("linux/arm64\n")]);
    let boot = rig.run().await.unwrap().suites;
    assert_eq!(boot[1].platform.as_deref(), Some("linux/amd64"));
    assert_eq!(boot[1].notes, ["emulated"]);
    let boot = rig.run().await.unwrap().suites;
    let why = "no linux/amd64 image 'kinhin-ci-linux' on this Mac (emulation pass)";
    assert_eq!(boot[1].skip_reason.as_deref(), Some(why));
    let mut rig = Rig::new(true).only(&["boot"], &[Docker]).thorough();
    rig.bench.config = config(
        "docker: {image: kinhin-ci-linux, platform: linux/amd64}",
        rig.bench.facts,
    );
    let boot = rig.run().await.unwrap().suites;
    assert_eq!(boot[0].notes, ["emulated"]);
    let why = "the configured platform already is linux/amd64";
    assert_eq!(boot[1].skip_reason.as_deref(), Some(why));
}

#[tokio::test(start_paused = true)]
async fn this_machine_itself_is_measured_when_asked_for() {
    for is_mac in [true, false] {
        let mut rig = Rig::new(is_mac).only(&["boot", "casual"], &[Host]);
        rig.options.include_host = true;
        let report = rig.run().await.unwrap();
        assert!(!has_failures(&report));
        assert_eq!(times(&report.suites[0]), [("spawn", 10.0), ("ready", 10.0)]);
        assert_eq!(report.suites[0].notes, ["unisolated"]);
        let platform = if is_mac { "macOS" } else { "linux" };
        assert_eq!(report.suites[1].platform.as_deref(), Some(platform));
        assert!(rig.is_clean());
        let first = &rig.commands.calls()[0];
        assert_eq!((first[0].as_str(), first[1].as_str()), ("/usr/bin/env", "-i"));
        assert!(first.iter().all(|word| !word.contains("TOKEN")));
    }
    let mut rig = Rig::new(true).only(&["boot"], &[Host]);
    rig.options.include_host = true;
    rig.bench.host_sandbox = HostSandboxMode::Refuse("the fleet".to_owned());
    let refused = rig.run().await.unwrap_err().to_string();
    let why = "the host runtime is not ready: the fleet asks for isolation, and jobs on this machine itself have none";
    assert_eq!(refused, why);
}

#[tokio::test(start_paused = true)]
async fn xcode_builds_a_generated_package_in_a_vm_with_macos() {
    let rig = Rig::new(true).only(&["xcode"], &[Tart]);
    let version = answer(0, "Xcode 26.1\nBuild version 17B55\n");
    rig.guests.tart.respond_to(sent(MacOs, scripts::XCODE_VERSION), version);
    let xcode = rig.first().await;
    assert_eq!(
        (xcode.notes.as_slice(), xcode.platform.as_deref()),
        (&["Xcode 26.1".to_owned()][..], Some("macOS"))
    );
    assert_eq!(times(&xcode), [("clean-build", 10.0), ("incremental-build", 10.0)]);
    let rig = Rig::new(true).only(&["xcode"], &[Tart]);
    rig.guests
        .tart
        .respond_to(sent(MacOs, scripts::XCODE_VERSION), answer(127, ""));
    let why = "xcodebuild is not in the guest — bake Xcode into the image";
    assert_eq!(rig.first().await.skip_reason.as_deref(), Some(why));
}

#[tokio::test(start_paused = true)]
async fn a_repository_is_cloned_when_there_is_one() {
    let mut rig = Rig::new(false).only(&["large"], &[Docker]);
    rig.options.network_url = Some(" https://example.com/a.git ".to_owned());
    let large = rig.first().await;
    assert_eq!(large.steps.last().map(|step| step.name.as_str()), Some("git-clone"));
    let clone = sent(Linux, &scripts::git_clone("https://example.com/a.git"));
    assert!(rig.guests.docker.scripts().contains(&clone));
}

#[tokio::test(start_paused = true)]
async fn a_step_can_say_how_much_it_moved_or_that_it_cannot_run() {
    let rig = Rig::new(false).only(&["casual", "large"], &[Docker]);
    let docker = &rig.guests.docker;
    docker.respond_to(sent(Linux, scripts::HAS_SWIFT), answer(1, ""));
    docker.respond_to(sent(Linux, scripts::UNTAR), answer(77, "x\nno tar here\n\n"));
    docker.respond_to(
        sent(Linux, &scripts::cpu_gzip(32)),
        answer(0, "KINHIN_BENCH_BYTES=1000\n"),
    );
    let report = rig.run().await.unwrap();
    let left_out = |suite: usize, name: &str| {
        let step = report.suites[suite]
            .steps
            .iter()
            .find(|step| step.name == name)
            .unwrap();
        (step.skipped, step.note.clone().unwrap(), step.throughput)
    };
    assert_eq!(left_out(0, "untar"), (Some(true), "no tar here".to_owned(), None));
    let why = "no Swift toolchain in the image".to_owned();
    assert_eq!(left_out(0, "swift-build"), (Some(true), why, None));
    let gzip = report.suites[1].steps.last().unwrap();
    assert_eq!(gzip.throughput, Some(100_000.0));
    assert_eq!(report.suites[0].status, Outcome::Ran);
}

#[tokio::test(start_paused = true)]
async fn a_video_is_built_twice_and_thoroughly_once_more() {
    let rig = Rig::new(false).only(&["video"], &[Docker]).thorough();
    rig.commands.on("inspect", [Reply::fails(1, "")]);
    let output = rig.disk.path().join("bench").join(RUN_ID).join("video-repo");
    let output = crate::video::Repository::new(rig.os.clone(), &output).output_folder();
    rig.os.before(kinhin_testkit::os::Call::Random, 1, move || {
        std::fs::create_dir_all(output.join("bench")).unwrap();
        std::fs::write(output.join("bench").join("bench.mp4"), vec![0; 5000]).unwrap();
    });
    let video = rig.first().await;
    let names = ["image-pull", "clean-build", "cached-build", "full-build"];
    assert_eq!(times(&video), names.map(|name| (name, 10.0)));
    assert_eq!(video.notes, ["image video:1"]);
    assert_eq!(video.steps[1].note.as_deref(), Some("4 KB written"));
    let calls = rig.commands.calls();
    let fast = calls.iter().filter(|call| call.contains(&"--fast".to_owned())).count();
    assert_eq!(fast, 2, "{calls:?}");
    // It has nothing of the fleet's, and needs no image of it.
    assert!(rig.guests.docker.routes().is_empty() && rig.is_clean());
}

#[tokio::test(start_paused = true)]
async fn the_emulated_architecture_is_the_other_one() {
    let mut rig = Rig::new(false).only(&["boot"], &[Docker]).thorough();
    rig.bench.facts.arch = HostArch::X86_64;
    rig.bench.config = config("docker: {image: kinhin-ci-linux}", rig.bench.facts);
    rig.bench.facts.os = HostOs::Windows;
    rig.commands.on("--format", [Reply::says("linux/arm64\n")]);
    let report = rig.run().await.unwrap();
    let platforms: Vec<_> = report
        .suites
        .iter()
        .filter_map(|suite| suite.platform.as_deref())
        .collect();
    assert_eq!(platforms, ["linux/amd64", "linux/arm64"]);
    assert_eq!(report.host.os, "Windows 26.1");
}

#[tokio::test(start_paused = true)]
async fn the_files_of_a_run_stay_when_asked_for() {
    let mut rig = Rig::new(false).only(&["boot"], &[Docker]);
    rig.options.keep = true;
    rig.run().await.unwrap();
    assert!(rig.disk.path().join("bench").join(RUN_ID).is_dir());
    let reports = Reports::new(rig.disk.path().join("bench"), rig.os.clone(), rig.bench.log.clone());
    assert_eq!(reports.list().len(), 1);
}
