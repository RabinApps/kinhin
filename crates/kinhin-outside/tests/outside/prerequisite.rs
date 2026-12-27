//! `OutsideRunnersOnDockerTests` and `OutsideRunningTests`: what a machine lacks.

use kinhin_domain::StepEnvironmentKind;
use kinhin_outside::prerequisite::{MacRunner, Machine, missing, missing_on_mac};

/// What a machine lacks that has everything but the programs in `lacks`.
fn without(lacks: &[&'static str], fuse: Option<&str>, has_landlock: bool, has_runner: bool) -> Option<String> {
    let lacks = lacks.to_vec();
    missing(&Machine {
        find: &move |name| (!lacks.contains(&name)).then(|| name.into()),
        fuse_settings: fuse.map(str::to_owned),
        has_landlock,
        has_runner,
    })
}

const FUSE: Option<&str> = Some("# mount_max = 1000\n user_allow_other # for kinhin\n");

#[test]
fn a_machine_with_everything_lacks_nothing() {
    assert_eq!(without(&[], FUSE, true, true), None);
}

#[test]
fn each_program_that_is_missing_has_a_command() {
    let lacks = |names: &[&'static str]| without(names, None, false, false).unwrap();
    assert_eq!(
        lacks(&["docker", "bwrap"]),
        "the docker CLI is not installed: kinhin setup repair docker"
    );
    for (name, package) in [
        ("bwrap", "bubblewrap"),
        ("socat", "socat"),
        ("mkfs.ext4", "e2fsprogs"),
        ("fuse2fs", "fuse2fs"),
        ("fusermount3", "fuse3"),
    ] {
        let why = lacks(&[name]);
        assert!(why.starts_with(&format!("{name}, for ")), "{why}");
        assert!(
            why.ends_with(&format!("is not installed: sudo apt-get install -y {package}")),
            "{why}"
        );
    }
}

#[test]
fn the_rest_of_the_machine_is_looked_at_too() {
    for fuse in [None, Some("#user_allow_other"), Some("user_allow_others")] {
        let why = without(&[], fuse, true, true).unwrap();
        assert!(why.starts_with("Docker cannot reach the steps' disk"), "{why}");
    }
    let why = without(&[], FUSE, false, false).unwrap();
    assert!(why.starts_with("this kernel does not run Landlock"), "{why}");
    assert_eq!(
        without(&[], FUSE, true, false).unwrap(),
        "the Bitbucket runner is not installed on this host: kinhin setup repair host-agent"
    );
}

#[test]
fn a_mac_needs_the_runtime_and_the_runner() {
    use StepEnvironmentKind::{AppleContainer, Docker, TartVm};

    let lacks = |steps, names: &[&'static str], runner| {
        let names = names.to_vec();
        missing_on_mac(
            steps,
            &move |name| (!names.contains(&name)).then(|| name.into()),
            runner,
            "/p",
        )
    };
    let ready = MacRunner::Ready;
    for (steps, names, why) in [
        (
            TartVm,
            &["tart", "softnet"][..],
            "tart is not installed: kinhin setup repair tart",
        ),
        (
            TartVm,
            &["softnet"],
            "Softnet is not installed: kinhin setup repair tart",
        ),
        (
            AppleContainer,
            &["container"],
            "the Apple container CLI is not installed: ",
        ),
        (
            Docker,
            &[],
            "strict Bitbucket steps run in Docker containers only on a Linux host",
        ),
    ] {
        let said = lacks(steps, names, ready).unwrap();
        assert!(said.starts_with(why), "{said}");
    }
    for steps in [TartVm, AppleContainer] {
        assert_eq!(lacks(steps, &[], ready), None);
        assert_eq!(
            lacks(steps, &[], MacRunner::Missing).unwrap(),
            "the Bitbucket runner is not installed on this Mac: kinhin setup repair host-agent"
        );
        assert_eq!(
            lacks(steps, &[], MacRunner::WithoutJdk).unwrap(),
            "the Bitbucket runner's JDK is missing: delete /p, then kinhin setup repair host-agent"
        );
    }
    // Neither needs what the other one runs on.
    assert_eq!(lacks(AppleContainer, &["tart", "softnet"], ready), None);
    assert_eq!(lacks(TartVm, &["container"], ready), None);
}
