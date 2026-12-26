//! Runs that cannot begin, that fail and that are cancelled.

use std::fs::File;
use std::io::ErrorKind;
use std::sync::Arc;

use kinhin_config::ToolchainPlatform::{Linux, MacOs};
use kinhin_domain::RuntimeId::{self, AppleContainer, Docker, Host, HyperV, Tart};
use kinhin_domain::bench::BenchmarkOutcome as Outcome;
use kinhin_domain::{CategorizedError, DockerPlatform, ErrorCategory, HostOs, RuntimeHealth, ShellResult};
use kinhin_images::RunningGuest;
use kinhin_testkit::command::Reply;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};

use super::super::samples::{RUN_ID, Rig, answer, config, sent, times};
use super::super::toolchain_plan::plan;
use super::super::{BenchError, Progress, scripts, summary};
use crate::tasks::samples::lines;

async fn refusal(rig: &Rig) -> String {
    let error = rig.run().await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert!(rig.is_clean());
    error.to_string()
}

#[tokio::test(start_paused = true)]
async fn a_runtime_that_was_asked_for_has_to_work() {
    let rig = Rig::new(false).only(&["boot"], &[Tart]);
    assert_eq!(
        refusal(&rig).await,
        "the tart runtime is not ready: Tart VMs only run on a Mac"
    );
    let mut rig = Rig::new(false).only(&["boot"], &[Docker]);
    rig.bench.config.docker.as_mut().unwrap().platform = DockerPlatform::WindowsAmd64;
    let why =
        "the docker runtime is not ready: benchmarks run in Linux containers, and docker.platform is windows/amd64";
    assert_eq!(refusal(&rig).await, why);
    let mut rig = Rig::new(false).only(&["boot"], &[HyperV]);
    let why = "the hyperV runtime is not ready: kinhin has no benchmarks for Hyper-V VMs yet";
    assert_eq!(refusal(&rig).await, why);
    rig.bench.config.hyperv = Some(kinhin_config::HyperV::new("base.vhdx".to_owned()));
    assert_eq!(rig.bench.image(HyperV), "base.vhdx");
    let mut rig = Rig::new(false).only(&["boot"], &[Host]);
    rig.options.include_host = true;
    rig.bench.facts.os = HostOs::Windows;
    let why = "the host runtime is not ready: the scripts of a benchmark need a Mac or Linux";
    assert_eq!(refusal(&rig).await, why);
    let rig = Rig::new(true).only(&["boot"], &[AppleContainer]);
    let missing = RuntimeHealth::Missing {
        tool: "container".to_owned(),
        fix: "brew install container".to_owned(),
    };
    rig.guests.apple.set_health(missing);
    let why = "the appleContainer runtime is not ready: container is not installed (brew install container)";
    assert_eq!(refusal(&rig).await, why);
    rig.guests.apple.set_health(RuntimeHealth::Broken("stopped".to_owned()));
    assert_eq!(refusal(&rig).await, "the appleContainer runtime is not ready: stopped");
    rig.guests.apple.set_health(RuntimeHealth::TimedOut("slow".to_owned()));
    assert_eq!(refusal(&rig).await, "the appleContainer runtime is not ready: slow");
    rig.guests.apple.set_health(RuntimeHealth::Ready);
    rig.commands.on("inspect", [Reply::Missing]);
    let why = "image 'kinhin-ci-linux' is not on this Mac for appleContainer; run `kinhin image prepare` first";
    assert_eq!(refusal(&rig).await, why);
}

#[tokio::test(start_paused = true)]
async fn without_any_runtime_there_is_nothing_to_measure() {
    let mut rig = Rig::new(false);
    rig.commands.on("inspect", [Reply::fails(1, "")]);
    let why = "nothing to benchmark: no runtime is ready on this machine (run `kinhin doctor`)";
    assert_eq!(refusal(&rig).await, why);
    // The boot suite alone, and any other, say it for each runtime instead.
    rig.options.suites = vec!["casual".to_owned().into()];
    let casual = rig.first().await;
    let why = "image 'kinhin-ci-linux' is not on this machine — run `kinhin image prepare` first";
    assert_eq!(
        (casual.status, casual.skip_reason.as_deref()),
        (Outcome::Skipped, Some(why))
    );
    rig.bench.video.find = Arc::new(|_| None);
    assert!(
        refusal(&rig.only(&["casual"], &[Docker]))
            .await
            .starts_with("image 'kinhin-ci-linux' is not")
    );
}

#[tokio::test(start_paused = true)]
async fn the_runtime_of_the_fleet_is_measured_first() {
    for (text, expected) in [
        ("container: {image: ci}", AppleContainer),
        ("docker: {image: ci}", Docker),
        (
            "container: {image: ci, enabled: false}\ndocker: {image: ci, enabled: false}",
            Tart,
        ),
    ] {
        let mut rig = Rig::new(true);
        rig.options.suites = vec!["casual".to_owned().into()];
        rig.bench.config = config(text, rig.bench.facts);
        assert_eq!(rig.first().await.runtime, expected.as_str());
    }
}

#[tokio::test(start_paused = true)]
async fn a_disk_with_too_little_room_is_left_alone() {
    let mut rig = Rig::new(false).only(&["large"], &[Docker]);
    rig.guests.free_disk_gb = 9;
    rig.bench.guests = Arc::new(rig.guests.clone());
    assert_eq!(
        refusal(&rig).await,
        "a benchmark needs about 10 GB free disk, but only 9 GB is free"
    );
    let mut rig = Rig::new(true).only(&["boot"], &[Tart]);
    rig.guests.free_disk_gb = 50;
    rig.bench.guests = Arc::new(rig.guests.clone());
    assert_eq!(
        refusal(&rig).await,
        "a benchmark needs about 51 GB free disk, but only 50 GB is free"
    );
    // Without a Mac there are no VMs that need room.
    let mut rig = Rig::new(false);
    rig.options.suites = vec!["boot".to_owned().into()];
    rig.guests.free_disk_gb = 9;
    rig.bench.guests = Arc::new(rig.guests.clone());
    rig.run().await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_disk_that_refuses_is_named_and_nothing_stays() {
    for (call, nth, expected) in [
        (Call::CreateDir, 1, "the benchmark cannot write its lock: "),
        (Call::TryLockExclusive, 1, "the benchmark cannot write its lock: "),
        (
            Call::CreateDir,
            2,
            "the benchmark cannot write a folder for its files: ",
        ),
    ] {
        let rig = Rig::new(false).only(&["boot"], &[Docker]);
        rig.os.fail(call, nth, ErrorKind::PermissionDenied);
        let refused = refusal(&rig).await;
        assert!(refused.starts_with(expected), "{refused}");
    }
    let rig = Rig::new(false);
    rig.os.fail(Call::Random, 1, ErrorKind::Other);
    assert!(rig.bench.new_run_id().is_err());
    let id = rig.bench.new_run_id().unwrap();
    assert!(id.starts_with("bench-2027011") && id.len() == 26, "{id}");

    let rig = Rig::new(false).only(&["boot"], &[Docker]);
    rig.os.fail(Call::Random, 1, ErrorKind::Other);
    let progress = Progress::default();
    let run = async || rig.bench.run_once(&rig.options, &progress, &rig.cancel).await;
    assert!(run().await.is_err());
    assert!(run().await.unwrap().run_id.starts_with("bench-2027011"));
}

#[tokio::test(start_paused = true)]
async fn files_that_cannot_be_removed_are_named() {
    let rig = Rig::new(false).only(&["boot"], &[Docker]);
    rig.os.fail(Call::RemoveDirAll, 1, ErrorKind::PermissionDenied);
    rig.run().await.unwrap();
    let logged = lines(&rig.bench.log);
    assert!(
        logged
            .iter()
            .any(|line| line.starts_with("removing the benchmark files failed: ")),
        "{logged:?}"
    );
}

// BenchmarkRunnerTests: one suite that fails does not end the others.
#[tokio::test(start_paused = true)]
async fn a_suite_that_fails_says_why_and_the_next_one_runs() {
    let rig = Rig::new(false).only(&["boot", "casual", "large", "toolchains"], &[Docker]);
    let docker = &rig.guests.docker;
    docker.respond_to(scripts::apart_from_input("true"), answer(1, ""));
    docker.respond_once_to("true", answer(1, "one\n\ntwo\n"));
    docker.respond_to(sent(Linux, scripts::GIT_COMMIT), answer(1, ""));
    docker.respond_to(sent(Linux, &scripts::cpu_setup(32)), answer(1, "no room\n"));
    let report = rig.run().await.unwrap();
    let errors: Vec<_> = report.suites.iter().filter_map(|suite| suite.error.clone()).collect();
    assert_eq!(errors[0], "benchmark step 'exec-ready' failed: one\ntwo");
    assert!(
        errors[1].starts_with("benchmark step 'exec-overhead' failed: "),
        "{errors:?}"
    );
    assert_eq!(errors[2], "benchmark step 'cpu-gzip (setup)' failed: no room");
    assert_eq!(report.suites[2].steps.len(), 3);
    assert!(rig.is_clean());
    let rig = Rig::new(false).only(&["casual"], &[Docker]);
    rig.guests
        .docker
        .respond_to(sent(Linux, scripts::GIT_COMMIT), answer(1, ""));
    let casual = rig.first().await;
    assert!(
        casual
            .error
            .unwrap()
            .starts_with("benchmark step 'git-commit' failed: ")
    );
}

#[tokio::test(start_paused = true)]
async fn an_instance_that_does_not_start_is_tried_once_more_only_as_a_vm() {
    let refuse = || FakeError::new("no address").into();
    for (runtime, status, tries) in [(Tart, Outcome::Ran, 2), (AppleContainer, Outcome::Failed, 1)] {
        let rig = Rig::new(true).only(&["large"], &[runtime]);
        let fake = if runtime == Tart {
            &rig.guests.tart
        } else {
            &rig.guests.apple
        };
        fake.control().fail_next(RuntimeOperation::AwaitReady, refuse);
        assert_eq!(rig.first().await.status, status);
        assert_eq!(fake.control().count(RuntimeOperation::Provision), tries);
        assert!(rig.is_clean());
    }
    let rig = Rig::new(true).only(&["toolchains"], &[AppleContainer]);
    rig.guests
        .apple
        .control()
        .fail_always(RuntimeOperation::Provision, refuse);
    assert_eq!(rig.first().await.error.as_deref(), Some("no address"));
}

#[tokio::test(start_paused = true)]
async fn a_vm_that_does_not_say_what_it_is_cannot_be_used() {
    let mut rig = Rig::new(true).only(&["casual", "xcode"], &[Tart]);
    let tart = Arc::new(FakeRuntime::new(Tart));
    tart.respond_to(scripts::apart_from_input("uname -s"), answer(0, "Plan 9"));
    rig.guests.tart = tart;
    rig.bench.guests = Arc::new(rig.guests.clone());
    let error = rig.first().await.error.unwrap();
    assert_eq!(error, "benchmark step 'guest detection' failed: Plan 9");
    let tart = Arc::new(FakeRuntime::new(Tart));
    tart.respond_to(scripts::apart_from_input("uname -s"), answer(0, "Linux\n"));
    rig.guests.tart = tart;
    rig.bench.guests = Arc::new(rig.guests.clone());
    let report = rig.run().await.unwrap();
    assert_eq!(report.suites[0].platform.as_deref(), Some("linux"));
    assert_eq!(
        report.suites[1].skip_reason.as_deref(),
        Some("Xcode needs a macOS guest")
    );
}

#[tokio::test(start_paused = true)]
async fn an_instance_that_cannot_be_removed_is_tried_twice_and_named() {
    let rig = Rig::new(false).only(&["casual"], &[Docker]);
    let control = rig.guests.docker.control();
    control.fail_always(RuntimeOperation::Teardown, || FakeError::new("stuck").into());
    rig.run().await.unwrap();
    assert_eq!(control.count(RuntimeOperation::Teardown), 2);
    let logged = lines(&rig.bench.log);
    assert!(
        logged.contains(&"removing the benchmark instance failed: stuck".to_owned()),
        "{logged:?}"
    );
}

// BenchmarkRunnerTests: cancelling at any step leaves nothing behind.
#[tokio::test(start_paused = true)]
async fn whenever_it_is_cancelled_nothing_is_left() {
    let all = ["boot", "casual", "xcode", "large", "toolchains"];
    for (runtime, operation) in [
        (Docker, RuntimeOperation::Provision),
        (Docker, RuntimeOperation::AwaitReady),
        (Docker, RuntimeOperation::ExecRegistration),
        (Tart, RuntimeOperation::CloneImage),
        (Tart, RuntimeOperation::Address),
        (Tart, RuntimeOperation::Stop),
    ] {
        for suites in [&all[..], &all[1..], &all[4..]] {
            let rig = Rig::new(true).only(suites, &[runtime]);
            let fake = if runtime == Tart {
                &rig.guests.tart
            } else {
                &rig.guests.docker
            };
            let mut parked = fake.control().park_next(operation);
            if fake.control().count(operation) == 0 && runtime == Tart && suites.len() < all.len() {
                continue;
            }
            let ending = async {
                parked.reached().await;
                rig.cancel.cancel();
            };
            let (ended, ()) = tokio::join!(rig.run(), ending);
            assert_eq!(ended, Err(BenchError::Cancelled), "{operation:?} {suites:?}");
            assert!(rig.is_clean(), "{operation:?} {suites:?}");
        }
    }
}

#[tokio::test(start_paused = true)]
async fn a_question_before_the_run_can_be_cancelled_too() {
    for (argument, before) in [("inspect", 0), ("inspect", 1), ("info", 0), ("run", 0)] {
        let rig = Rig::new(false).only(&["video"], &[Docker]);
        let replies = vec![Reply::says(""); before].into_iter().chain([Reply::Hangs]);
        rig.commands.on(argument, replies);
        // The run comes first, and goes on until the command hangs.
        let ending = async { rig.cancel.cancel() };
        let (ended, ()) = tokio::join!(rig.run(), ending);
        assert_eq!(ended, Err(BenchError::Cancelled), "{argument}");
        assert!(rig.is_clean());
    }
}

#[tokio::test(start_paused = true)]
async fn a_video_that_is_not_built_shows_the_end_of_its_output() {
    let rig = Rig::new(false).only(&["video"], &[Docker]);
    let text: String = (1..=9)
        .map(|line| ["line ", &line.to_string(), "\n"].concat())
        .collect();
    let failed = ShellResult {
        exit_code: 3,
        stdout: format!("{text}open"),
        stderr: String::new(),
    };
    rig.commands.on("run", [Reply::Ends(failed)]);
    let error = rig.first().await.error.unwrap();
    let tail = "line 4\nline 5\nline 6\nline 7\nline 8\nline 9\nopen";
    assert_eq!(
        error,
        format!("benchmark step 'clean-build' failed: the video build exited 3\n{tail}")
    );
    rig.commands.on("info", [Reply::fails(1, "")]);
    let skipped = rig.first().await;
    assert_eq!(
        skipped.skip_reason.as_deref(),
        Some("docker is not usable: the Docker daemon is not running")
    );
    let rig = Rig::new(false).only(&["video"], &[Docker]);
    rig.commands.on("inspect", [Reply::fails(1, "")]);
    rig.commands.on("pull", [Reply::fails(1, "")]);
    let error = rig.first().await.error.unwrap();
    assert!(
        error.starts_with("benchmark step 'image-pull' failed: could not get the video image"),
        "{error}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_project_is_copied_and_built_when_it_fits() {
    let mut rig = Rig::new(true).only(&["xcode"], &[Tart]);
    let project = rig.disk.path().join("app");
    std::fs::create_dir(&project).unwrap();
    rig.options.project_path = Some(project.display().to_string());
    let failed = rig.first().await.error.unwrap();
    assert!(failed.starts_with("benchmark step 'project-copy' failed: "), "{failed}");
    // The command that packs it is only pretended, so its archive comes with the folder that it is written to.
    let write = |size: u64| {
        let (os, folder) = (rig.os.clone(), rig.disk.path().join("bench").join(RUN_ID));
        let file = folder.join("project.tar");
        os.before_for(&file.clone(), Call::Metadata, 1, move || {
            File::create(&file).unwrap().set_len(size).unwrap();
        });
    };
    write(3);
    let xcode = rig.first().await;
    let steps = ["project-copy", "clean-build", "incremental-build"];
    assert_eq!(times(&xcode), steps.map(|name| (name, 10.0)));
    assert_eq!(xcode.steps[0].throughput, Some(300.0));
    let calls = rig.commands.calls();
    let tar = calls.last().unwrap();
    assert_eq!(
        (tar[0].as_str(), &tar[1..3]),
        ("/usr/bin/tar", &["--exclude", ".git"].map(str::to_owned)[..])
    );
    write(129 * 1024 * 1024);
    let why = "invalid benchmark option: --project is 129 MB after excluding .git, .build and node_modules; the cap is \
               128 MB";
    assert_eq!(rig.first().await.error.as_deref(), Some(why));
    // Without a scheme there is nothing to build, and so nothing to build again.
    write(3);
    let build = sent(MacOs, &scripts::project_build(false));
    rig.guests.tart.respond_to(build, answer(77, "no scheme\n"));
    let xcode = rig.first().await;
    assert_eq!((xcode.steps.len(), xcode.steps[1].skipped), (2, Some(true)));
}

#[tokio::test(start_paused = true)]
async fn a_project_that_cannot_be_packed_is_named() {
    let mut rig = Rig::new(true).only(&["xcode"], &[Tart]);
    rig.options.project_path = Some(rig.disk.path().display().to_string());
    for (reply, expected) in [
        (Reply::fails(2, "tar: no"), "tar: no"),
        (Reply::Missing, "Failed to launch process"),
    ] {
        let mut rig = Rig::new(true).only(&["xcode"], &[Tart]);
        rig.options.project_path = Some(rig.disk.path().display().to_string());
        rig.commands.on("-cf", [reply]);
        let error = rig.first().await.error.unwrap();
        assert!(error.contains(expected), "{error}");
    }
    rig.commands.on("-cf", [Reply::Hangs]);
    let ending = async { rig.cancel.cancel() };
    let (ended, ()) = tokio::join!(rig.run(), ending);
    assert_eq!(ended, Err(BenchError::Cancelled));
}

/// A machine with a project for the Xcode suite, which `tar` seems to pack.
fn with_project() -> Rig {
    let mut rig = Rig::new(true).only(&["xcode"], &[Tart]);
    rig.options.project_path = Some(rig.disk.path().display().to_string());
    let file = rig.disk.path().join("bench").join(RUN_ID).join("project.tar");
    rig.os.before_for(&file.clone(), Call::Metadata, 1, move || {
        drop(File::create(&file).unwrap());
    });
    rig
}

fn with_tools(runtime: RuntimeId) -> Rig {
    let mut rig = Rig::new(true).only(&["toolchains"], &[runtime]).thorough();
    rig.options.toolchains = ["typescript", "fastlane", "lua"].map(str::to_owned).to_vec();
    let (guest, platform, fake) = if runtime == Tart {
        (RunningGuest::MacVm, MacOs, &rig.guests.tart)
    } else {
        (RunningGuest::Container, Linux, &rig.guests.docker)
    };
    for id in ["node", "typescript"] {
        let check = plan(id, guest).unwrap().installation.check;
        fake.respond_once_to(sent(platform, &format!("{{ {check}; }} >/dev/null")), answer(127, ""));
    }
    rig
}

/// Whatever call to a runtime fails, the run ends with a report that says so, and nothing is left.
#[tokio::test(start_paused = true)]
async fn whichever_call_fails_the_report_says_so_and_nothing_is_left() {
    let with_network = || {
        let mut rig = Rig::new(true).only(&["large"], &[Docker]);
        rig.options.network_url = Some("https://example.com/a".to_owned());
        rig
    };
    let rigs: [(RuntimeId, Box<dyn Fn() -> Rig>); 9] = [
        (
            Docker,
            Box::new(|| Rig::new(true).only(&["boot"], &[Docker]).thorough()),
        ),
        (Tart, Box::new(|| Rig::new(true).only(&["boot"], &[Tart]))),
        (
            AppleContainer,
            Box::new(|| Rig::new(true).only(&["boot"], &[AppleContainer])),
        ),
        (Docker, Box::new(|| Rig::new(true).only(&["casual"], &[Docker]))),
        (Docker, Box::new(with_network)),
        (Tart, Box::new(|| Rig::new(true).only(&["xcode"], &[Tart]))),
        (Tart, Box::new(with_project)),
        (Docker, Box::new(|| with_tools(Docker))),
        (Tart, Box::new(|| with_tools(Tart))),
    ];
    for (runtime, make) in rigs {
        let fake = |rig: &Rig| match runtime {
            Tart => Arc::clone(&rig.guests.tart),
            Docker => Arc::clone(&rig.guests.docker),
            _ => Arc::clone(&rig.guests.apple),
        };
        let clean = make();
        clean.run().await.unwrap();
        for operation in [
            RuntimeOperation::Provision,
            RuntimeOperation::AwaitReady,
            RuntimeOperation::ExecRegistration,
            RuntimeOperation::CloneImage,
            RuntimeOperation::Address,
            RuntimeOperation::Stop,
        ] {
            for successes in 0..fake(&clean).control().count(operation) {
                let rig = make();
                let fail = || FakeError::new("injected").into();
                fake(&rig).control().fail_after(operation, successes, fail);
                let report = rig.run().await.unwrap();
                let text = summary(&report);
                // A file that stays in the guest is no failure.
                let is_logged = lines(&rig.bench.log).iter().any(|line| line.contains("injected"));
                assert!(
                    text.contains("injected") || is_logged,
                    "{operation:?} {successes}: {text}"
                );
                assert!(rig.is_clean(), "{operation:?} {successes}");
            }
        }
    }
}

#[tokio::test(start_paused = true)]
async fn a_machine_without_the_vm_image_says_so() {
    let mut rig = Rig::new(true);
    rig.options.suites = vec!["toolchains".to_owned().into()];
    rig.options.toolchains = vec!["jq".to_owned()];
    let image = rig.bench.config.image.name.clone();
    rig.guests.tart.lose_image(&image);
    let why = format!("image '{image}' is not on this Mac — run `kinhin image prepare` first");
    assert_eq!(rig.first().await.skip_reason, Some(why));
    let control = rig.guests.tart.control();
    control.fail_always(RuntimeOperation::Images, || FakeError::new("tart broke").into());
    let why = "could not list images: tart broke";
    assert_eq!(rig.first().await.skip_reason.as_deref(), Some(why));
}

#[tokio::test(start_paused = true)]
async fn without_a_choice_videos_take_what_works() {
    for (apple, docker, expected) in [
        (true, true, AppleContainer),
        (false, true, Docker),
        (false, false, AppleContainer),
    ] {
        let mut rig = Rig::new(true);
        rig.options.suites = vec!["video".to_owned().into()];
        for (works, fake) in [(apple, &rig.guests.apple), (docker, &rig.guests.docker)] {
            if !works {
                fake.set_health(RuntimeHealth::Broken("off".to_owned()));
            }
        }
        let video = rig.first().await;
        let has_run = video.status == Outcome::Ran;
        assert_eq!((video.runtime.as_str(), has_run), (expected.as_str(), apple || docker));
    }
}

#[tokio::test(start_paused = true)]
async fn the_machine_itself_can_fail_too() {
    let rig = || {
        let mut rig = Rig::new(true).only(&["boot"], &[Host]);
        rig.options.include_host = true;
        rig
    };
    let refused = rig();
    let folder = refused.disk.path().join("bench").join(RUN_ID).join("host");
    refused
        .os
        .fail_for(&folder, Call::CreateDir, 1, ErrorKind::PermissionDenied);
    let error = refused.first().await.error.unwrap();
    assert!(
        error.starts_with("the benchmark cannot write a folder for its scripts: "),
        "{error}"
    );
    let missing = rig();
    missing.commands.on("-ls", [Reply::Missing]);
    let error = missing.first().await.error.unwrap();
    assert!(error.starts_with("Failed to launch process"), "{error}");
    let hanging = rig();
    hanging.commands.on("-ls", [Reply::Hangs]);
    let ending = async { hanging.cancel.cancel() };
    let (ended, ()) = tokio::join!(hanging.run(), ending);
    assert_eq!(ended, Err(BenchError::Cancelled));
}

#[tokio::test(start_paused = true)]
async fn a_run_that_is_cancelled_before_it_begins_does_nothing() {
    for suites in [&["boot"][..], &["video"]] {
        let rig = Rig::new(true).only(suites, &[Docker]);
        rig.cancel.cancel();
        assert_eq!(rig.run().await, Err(BenchError::Cancelled));
        assert!(rig.guests.docker.routes().is_empty());
    }
}

#[tokio::test(start_paused = true)]
async fn a_name_that_no_instance_can_have_is_refused() {
    for (suites, runtime) in [("casual", Docker), ("boot", Docker), ("boot", Tart)] {
        let rig = Rig::new(true).only(&[suites], &[runtime]);
        let progress = Progress::default();
        let report = rig.bench.run("bench-a b", &rig.options, &progress, &rig.cancel).await;
        assert_eq!(report.unwrap().suites[0].status, Outcome::Failed);
        assert!(rig.guests.docker.routes().is_empty());
    }
}

#[tokio::test(start_paused = true)]
async fn a_report_that_cannot_be_written_is_an_error() {
    let rig = Rig::new(false).only(&["boot"], &[Docker]);
    rig.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    let refused = refusal(&rig).await;
    assert!(
        refused.starts_with("the benchmark cannot write its report: "),
        "{refused}"
    );
}

#[tokio::test(start_paused = true)]
async fn options_that_make_no_sense_are_refused_first() {
    let rig = Rig::new(false).only(&[], &[Docker]);
    assert_eq!(refusal(&rig).await, "invalid benchmark option: no suite selected");
}

#[tokio::test(start_paused = true)]
async fn a_question_about_another_architecture_can_be_cancelled() {
    let rig = Rig::new(false).only(&["boot"], &[Docker]).thorough();
    rig.commands.on("--format", [Reply::Hangs]);
    let ending = async { rig.cancel.cancel() };
    let (ended, ()) = tokio::join!(rig.run(), ending);
    assert_eq!(ended, Err(BenchError::Cancelled));
}

#[tokio::test(start_paused = true)]
async fn a_project_that_vanishes_or_a_disk_that_refuses_is_named() {
    let mut rig = Rig::new(true).only(&["xcode"], &[Tart]);
    let project = rig.disk.path().join("app");
    std::fs::create_dir(&project).unwrap();
    rig.options.project_path = Some(project.display().to_string());
    rig.os.fail_for(&project, Call::Metadata, 2, ErrorKind::NotFound);
    let error = rig.first().await.error.unwrap();
    assert!(error.ends_with("is not a directory"), "{error}");
    let rig = Rig::new(false).only(&["video"], &[Docker]);
    rig.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    let error = rig.first().await.error.unwrap();
    assert!(
        error.starts_with("the benchmark cannot write the video to build: "),
        "{error}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_full_build_can_fail_too() {
    let rig = Rig::new(false).only(&["video"], &[Docker]).thorough();
    rig.commands
        .on("run", [Reply::says(""), Reply::says(""), Reply::fails(4, "")]);
    let error = rig.first().await.error.unwrap();
    assert_eq!(error, "benchmark step 'full-build' failed: the video build exited 4");
}

#[tokio::test(start_paused = true)]
async fn a_guest_that_ends_while_it_is_asked_for_its_disk_fails_its_tool() {
    let mut rig = Rig::new(true).only(&["toolchains"], &[Docker]).thorough();
    rig.options.toolchains = vec!["jq".to_owned()];
    let docker = &rig.guests.docker;
    let installation = plan("jq", RunningGuest::Container).unwrap().installation;
    let check = format!("{{ {}; }} >/dev/null", installation.check);
    docker.respond_to(sent(Linux, &check), answer(1, ""));
    docker.respond_to(sent(Linux, &installation.script), answer(1, "no space"));
    let fail = || FakeError::new("it ended").into();
    docker.control().fail_after(RuntimeOperation::ExecRegistration, 2, fail);
    let rows = rig.first().await.toolchains.unwrap();
    assert_eq!(rows[0].note.as_deref(), Some("it ended"));
}
