//! The files of an instance, what is in them, and the lines that the system gives.

use std::collections::BTreeMap;
use std::fs;
use std::path::Path;

use kinhin_domain::{InstanceNaming, ReferenceDate, StepEnvironmentKind};
use kinhin_outside::disk::{DiskLimit, DiskLook, Excess, image_bytes, make_file_system_arguments, mount_arguments};
use kinhin_outside::guest::{clone_command, preparation, step_command};
use kinhin_outside::layout::Layout;
use kinhin_outside::mount_table::{Mount, parse};
use kinhin_outside::process_table::{ProcessIdentity, ProcessStat};
use kinhin_outside::spec::{Spec, State};
use kinhin_outside::systemd::{helper_environment, run_arguments, unit_name};
use serde_json::{Value, json};

use crate::{instance, layout};

#[test]
fn the_files_have_the_names_of_swift() {
    let layout = layout();
    assert_eq!(layout.instance(), &instance());
    let root = "/srv/with space/kinhin-1-ab";
    let link = layout.link();
    // The start of the SHA-256 of the folder, so that every process arrives at the same link.
    assert_eq!(link, "/run/user/1000/kinhin-or-e8ea58281871d50e");
    for (path, expected) in [
        (layout.spec(), "spec.json"),
        (layout.state(), "state.json"),
        (layout.stopped(), "stopped"),
        (layout.lock(), "lock"),
        (layout.helper_log(), "helper.log"),
        (layout.guest_temporary(), "disk/guest-tmp"),
        (layout.secret_arguments(), "control/arguments"),
        (layout.sandbox_process(), "sandbox.json"),
        (layout.runner_log("r-1"), "r-1/runner.log"),
    ] {
        assert_eq!(path, format!("{root}/{expected}"));
    }
    assert_eq!(layout.linked_work(), format!("{link}/disk/work"));
    // The longest address of a socket on Linux has 107 bytes.
    assert!(layout.broker_socket().len() < 108 && layout.relay_socket().len() < 108);
    for bad in ["relative", "/a:b", "/a,b", "/a\nb"] {
        let refused = Layout::new(instance(), bad, "/run").unwrap_err().to_string();
        assert_eq!(
            refused,
            "kinhin-1-ab keeps its runner outside the VM: its folder's path has a character that cannot be shared"
        );
    }
}

fn spec() -> Spec {
    serde_json::from_value(json!({
        "id": "kinhin-1-ab", "image": "ci", "cpu": 2, "memoryMB": 4096, "bootTimeout": 60, "program": "/p"
    }))
    .unwrap()
}

/// Both forms are read by the Swift engine too.
#[test]
fn the_spec_and_the_state_are_those_of_swift() {
    assert_eq!(spec().environment(), StepEnvironmentKind::TartVm);
    let full = json!({
        "id": "kinhin-1-ab", "image": "ci", "cpu": 2, "memoryMB": 4096, "diskGB": 20, "reserveDiskGB": 5,
        "bootTimeout": 60, "program": "/p", "environment": "docker", "containerPath": "/usr/bin/docker",
        "platform": "linux/amd64"
    });
    let spec: Spec = serde_json::from_value(full.clone()).unwrap();
    assert_eq!(spec.environment(), StepEnvironmentKind::Docker);
    assert_eq!(serde_json::to_value(&spec).unwrap(), full);

    let helper = json!({"pid": 7, "startSeconds": 1234, "startMicroseconds": 0});
    let state: State = serde_json::from_value(json!({"helper": helper})).unwrap();
    assert_eq!((state.runner_since, state.ended), (None, None));
    assert_eq!(serde_json::to_value(&state).unwrap(), json!({"helper": helper}));
    let ended = json!({"helper": helper, "runnerSince": 788_000_000.5, "ended": true});
    let state: State = serde_json::from_value(ended.clone()).unwrap();
    assert!(
        state
            .runner_since
            .is_some_and(|since: ReferenceDate| serde_json::to_value(since).unwrap() == json!(788_000_000.5))
    );
    assert_eq!(serde_json::to_value(&state).unwrap(), ended);
}

/// The samples that a Swift test writes and reads as well.
#[test]
fn the_samples_of_swift_are_read_and_written_unchanged() {
    let samples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state");
    let read = |name| -> Value { serde_json::from_slice(&fs::read(samples.join(name)).unwrap()).unwrap() };

    let sample = read("outside-spec.json");
    let spec: Spec = serde_json::from_value(sample.clone()).unwrap();
    assert_eq!(spec.environment(), StepEnvironmentKind::Docker);
    assert_eq!((spec.disk_gb, spec.reserve_disk_gb), (Some(40), Some(20)));
    assert_eq!(serde_json::to_value(&spec).unwrap(), sample);

    let sample = read("outside-state.json");
    let state: State = serde_json::from_value(sample.clone()).unwrap();
    assert_eq!((state.helper.pid, state.ended), (4242, Some(true)));
    let written = serde_json::to_value(&state).unwrap();
    assert_eq!(written["helper"], sample["helper"]);
    // Swift writes whole seconds without a fraction.
    assert_eq!(written["runnerSince"].as_f64(), sample["runnerSince"].as_f64());
}

#[test]
fn a_step_ends_when_the_disk_cannot_hold_it() {
    const GB: u64 = 1 << 30;
    let limit = |disk_gb, reserve_disk_gb, environment| {
        DiskLimit::new(&Spec {
            disk_gb,
            reserve_disk_gb,
            environment,
            ..spec()
        })
    };
    let docker = Some(StepEnvironmentKind::Docker);
    let sizes = |limit: DiskLimit| (limit.limit / GB, limit.floor / GB);
    assert_eq!(sizes(limit(Some(20), Some(5), docker)), (20, 5));
    assert_eq!(sizes(limit(None, None, docker)), (8, 10));
    assert_eq!(sizes(limit(None, None, None)), (50, 10));

    let limit = limit(Some(20), Some(5), docker);
    let look = |free, left| DiskLook { free, left };
    assert_eq!(limit.excess(look(5 * GB, Some(0))), None);
    let low = limit.excess(look(5 * GB - GB / 4, Some(GB))).unwrap();
    assert_eq!(
        low.to_string(),
        "this Linux host has 4.8 GB of free disk space, less than the 5.0 GB to keep (reserve.disk_gb)"
    );
    let gone = limit.excess(look(9 * GB, None)).unwrap();
    assert_eq!(
        gone.to_string(),
        "the step's disk of 20.0 GB (docker.disk_gb) is no longer mounted"
    );
    let unknown = Excess::Unknown("EIO".to_owned());
    assert_eq!(
        unknown.to_string(),
        "the disk space the step uses cannot be measured: EIO"
    );

    let full =
        "kinhin: the step's folders on this Linux host are full: together they hold at most 20.0 GB (docker.disk_gb)\n";
    assert_eq!(limit.full_message(look(0, Some(1000))).as_deref(), Some(full));
    assert_eq!(limit.full_message(look(0, Some(GB))), None);
    assert_eq!(limit.full_message(look(0, None)), None);
    for (environment, machine, setting) in [
        (StepEnvironmentKind::TartVm, "this Mac", "vm.disk_gb"),
        (StepEnvironmentKind::AppleContainer, "this Mac", "container.disk_gb"),
    ] {
        let limit = DiskLimit { environment, ..limit };
        let full = limit.full_message(look(0, Some(1000))).unwrap();
        assert!(full.contains(&format!("folders on {machine} are full")) && full.ends_with(&format!("({setting})\n")));
        let low = limit.excess(look(0, Some(GB))).unwrap().to_string();
        assert!(low.starts_with(machine), "{low}");
        let gone = limit.excess(look(9 * GB, None)).unwrap().to_string();
        assert!(gone.contains(setting), "{gone}");
    }
    // The image and the map of its pieces stay below the limit.
    let image = image_bytes(limit.limit);
    assert!(image + image / 340 < 20 * GB && image > 19 * GB);
    assert_eq!(image_bytes(5), 0);
}

#[test]
fn the_disk_is_made_and_mounted_for_this_user() {
    let layout = layout();
    let image = "/srv/with space/kinhin-1-ab/disk.sparseimage";
    assert_eq!(
        make_file_system_arguments(&layout, 1001, 1002),
        [
            "-q",
            "-F",
            "-m",
            "0",
            "-O",
            "^has_journal,^resize_inode",
            "-E",
            "root_owner=1001:1002,lazy_itable_init=1,nodiscard",
            image
        ]
    );
    let options = "allow_other,default_permissions,noexec,nosuid,nodev";
    assert_eq!(
        mount_arguments(&layout),
        [image, "/srv/with space/kinhin-1-ab/disk", "-o", options]
    );
}

#[test]
fn the_mount_table_is_read_as_the_kernel_writes_it() {
    let text = concat!(
        "22 1 0:21 / /proc rw,nosuid shared:5 - proc proc rw\n",
        "90 22 0:55 / /srv/with\\040space/disk rw,noexec - fuse.fuse2fs /srv/with\\040space/disk.sparseimage rw\n",
        "91 22 0:56 / /a\\134b\\999c\\1 rw - ext4 /dev/vda rw\n",
        "too short\n",
        "1 2 3 - x y z\n",
        "92 22 0:57 / /x rw - ext4\n",
    );
    let mount = |point: &str, kind: &str, source: &str| Mount {
        point: point.to_owned(),
        kind: kind.to_owned(),
        source: source.to_owned(),
    };
    assert_eq!(
        parse(text),
        [
            mount("/proc", "proc", "proc"),
            mount(
                "/srv/with space/disk",
                "fuse.fuse2fs",
                "/srv/with space/disk.sparseimage"
            ),
            mount("/a\\b\\999c\\1", "ext4", "/dev/vda"),
        ]
    );
}

fn stat_line(name: &str, state: &str, parent: i32, started: &str) -> String {
    format!("42 ({name}) {state} {parent} 40 41 0 -1 4194560 1 2 3 4 5 6 7 8 20 0 1 0 {started} 100 200\n")
}

#[test]
fn a_process_is_known_by_its_start() {
    let stat = ProcessStat::parse(42, &stat_line("sh", "S", 7, "999")).unwrap();
    let identity = ProcessIdentity {
        pid: 42,
        start_seconds: 999,
        start_microseconds: 0,
    };
    assert_eq!((stat.identity, stat.parent, stat.session), (identity, 7, 41));
    // A name is the process's own to choose.
    let odd = ProcessStat::parse(42, &stat_line("a) Z 1 (b", "R", 7, "999"));
    assert_eq!(odd, Some(stat));
    for bad in [
        stat_line("sh", "Z", 7, "999"),
        stat_line("sh", "X", 7, "999"),
        stat_line("sh", "S", -1, "999"),
        stat_line("sh", "S", 7, "-3"),
        "42 (sh) S 7".to_owned(),
        "42 (sh)".to_owned(),
        "garbage".to_owned(),
    ] {
        assert_eq!(ProcessStat::parse(42, &bad), None, "{bad}");
    }
    let parent = |pid, start_seconds| ProcessIdentity {
        pid,
        start_seconds,
        start_microseconds: 0,
    };
    // A parent that started later was given the number of the real one.
    let children = [parent(7, 999), parent(7, 1000), parent(8, 1)].map(|parent| stat.is_child_of(&parent));
    assert_eq!(children, [true, false, false]);
}

/// `OutsideRunnerSystemdTests`.
#[test]
fn a_helper_gets_a_unit_of_its_own_and_little_else() {
    let unit = unit_name(&instance()).unwrap();
    assert_eq!(unit, "kinhin-outside-kinhin-1-ab.service");
    let long = InstanceNaming::default()
        .instance_id(&format!("kinhin-{}", "a".repeat(240)))
        .unwrap();
    assert_eq!(unit_name(&long), None);
    let ours = [
        ("PATH", "/bin"),
        ("KINHIN_TOKEN_MAIN", "s3cr3t"),
        ("KINHIN_TRIAL", "1"),
        ("HTTPS_PROXY", "x"),
    ];
    let ours = ours.map(|(name, value)| (name.to_owned(), value.to_owned()));
    let kept = helper_environment(ours, &["KINHIN_TRIAL"]);
    let expected = BTreeMap::from(
        [("KINHIN_TRIAL", "1"), ("PATH", "/bin")].map(|(name, value)| (name.to_owned(), value.to_owned())),
    );
    assert_eq!(kept, expected);

    let layout = Layout::new(instance(), "/srv/a$b", "/run").unwrap();
    assert_eq!(
        run_arguments(&unit, &layout, "/opt/kinhin", &kept),
        [
            "--user",
            "--collect",
            "--quiet",
            "--unit",
            &unit,
            "--property=KillMode=control-group",
            "--property=StandardInput=file:/srv/a$b/start-input",
            "--property=StandardOutput=null",
            "--property=StandardError=append:/srv/a$b/helper.log",
            "--working-directory=/srv/a$b",
            "--setenv=KINHIN_TRIAL=1",
            "--setenv=PATH=/bin",
            "--",
            "/opt/kinhin",
            "__outside-runner",
            "/srv/a$$b",
        ]
    );
}

#[test]
fn a_linux_guest_gets_what_macos_has() {
    let script = preparation("mounts it\n");
    for part in [
        "for tool in git rsync; do",
        "shares='/Volumes/My Shared Files'\nmounts it\nprintf",
        "line='[ -r /etc/zshenv ] && . /etc/zshenv # kinhin: Atlassian'\\''s runner writes /etc/zshenv'\n",
        "'#!/bin/bash\n# kinhin: a share'\\''s top folder",
        "/usr/local/bin/chmod",
    ] {
        assert!(script.contains(part), "{part}");
    }
    for name in ["MOUNT", "SHARES", "ZSHENV", "CHMOD"] {
        assert!(!script.contains(&format!("@{name}@")), "{name}");
    }
    assert_eq!(
        step_command("cd 'x' && y"),
        "exec /bin/zsh -c 'cd '\\''x'\\'' && y' </dev/null\n"
    );
}

/// `OutsideRunnerCloneTests`.
#[test]
fn a_clone_goes_through_a_disk_of_the_mac() {
    let script = clone_command("git clone 'x' .");
    assert!(script.starts_with("shared='/Volumes/My Shared Files/build'\n"));
    assert!(
        script.contains("/bin/zsh -c 'git clone '\\''x'\\'' .' </dev/null\nstatus=$?\n"),
        "{script}"
    );
    let steps = [
        "hdiutil create",
        "attach \"$shared\"",
        "git clone",
        "hdiutil detach",
        "/usr/bin/rsync",
    ];
    let places = steps.map(|step| script.find(step).unwrap());
    assert!(places.is_sorted(), "{places:?}");
    assert!(!script.contains('@'));
    // Whatever the command has is the command's.
    assert!(clone_command("echo @BUILD@").contains("-c 'echo @BUILD@'"));
}

#[test]
fn a_process_is_the_same_whoever_measured_its_start() {
    let of = |pid, start_seconds, start_microseconds| ProcessIdentity {
        pid,
        start_seconds,
        start_microseconds,
    };
    // `ps` tells no parts of a second, which the Swift engine's helper notes.
    assert!(of(7, 5, 0).is(&of(7, 5, 123)) && of(7, 5, 123).is(&of(7, 5, 0)) && of(7, 5, 123).is(&of(7, 5, 123)));
    for other in [of(8, 5, 123), of(7, 6, 123), of(7, 5, 124)] {
        assert!(!of(7, 5, 123).is(&other), "{other:?}");
    }
}
