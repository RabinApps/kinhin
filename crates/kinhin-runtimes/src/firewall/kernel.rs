//! The parts of the Linux kernel that the job of a strict container is kept away from, because bugs keep turning up there
//! and a CI job rarely needs them. The firewall's rules live in that kernel, so a bug there would remove them. Ported from
//! `StrictKernelSurface.swift`.
//!
//! Docker does it with its seccomp profile. Apple `container` applies none, but each container has a kernel of its own, so
//! kernel arguments turn the features off: `/proc/sys` is read-only to the job, which cannot undo it. Either way the
//! running container is checked.

/// The settings, each with its value.
const SETTINGS: [(&str, &str); 3] = [
    // No new user namespace: inside one a job holds CAP_NET_ADMIN and CAP_SYS_ADMIN, which strict dropped, and so reaches
    // nf_tables and the mount code.
    ("user.max_user_namespaces", "0"),
    // No bpf() without CAP_BPF. 1 cannot be lowered again until the kernel restarts.
    ("kernel.unprivileged_bpf_disabled", "1"),
    // No io_uring for anyone.
    ("kernel.io_uring_disabled", "2"),
];

/// The arguments of `container run`. The kernel itself applies `sysctl.*` before it starts the first process.
pub(super) fn arguments() -> impl Iterator<Item = String> {
    let settings = SETTINGS.into_iter();
    settings.flat_map(|(name, value)| ["--kernel-arg".to_owned(), format!("sysctl.{name}={value}")])
}

/// Shell lines that end the probe of an Apple container whose kernel ignored [`arguments`]. A setting that the kernel does
/// not have belongs to a feature it does not have. `proc` is for tests.
pub(super) fn settings_check(proc: &str) -> String {
    let checks = SETTINGS.map(|(name, value)| {
        let path = format!("{proc}/sys/{}", name.replace('.', "/"));
        format!(
            r#"if [ -e {path} ]; then
  value=$(cat {path})
  [ "$value" = {value} ] || {{ echo "kernel setting {name} is '$value', not {value}"; exit 1; }}
fi"#
        )
    });
    checks.join("\n")
}

/// Shell lines that end the probe when the Docker daemon applies no seccomp profile. `proc` is for tests.
pub(super) fn seccomp_check(proc: &str) -> String {
    format!(
        r#"seccomp=
while read -r key value; do
  if [ "$key" = Seccomp: ]; then seccomp=$value; fi
done < {proc}/self/status
[ "$seccomp" = 2 ] || {{ echo "the Docker daemon applies no seccomp profile (mode ${{seccomp:-unknown}}); remove seccomp-profile: unconfined from its settings"; exit 1; }}"#
    )
}

/// `StrictKernelSurfaceTests`.
#[cfg(test)]
mod tests {
    use super::*;

    // testAStrictAppleContainerTurnsTheKernelFeaturesOff
    #[test]
    fn the_arguments_are_swifts() {
        let arguments: Vec<_> = arguments().collect();
        assert_eq!(
            arguments.join(" "),
            "--kernel-arg sysctl.user.max_user_namespaces=0 --kernel-arg sysctl.kernel.unprivileged_bpf_disabled=1 \
             --kernel-arg sysctl.kernel.io_uring_disabled=2"
        );
    }

    /// Runs the script with the bash of this machine. Returns whether it went through, and what it said.
    #[cfg(unix)]
    fn run(script: &str) -> (bool, String) {
        let script = format!("{script}\necho passed");
        let output = std::process::Command::new("bash")
            .args(["-c", &script])
            .output()
            .unwrap();
        (output.status.success(), String::from_utf8(output.stdout).unwrap())
    }

    // testTheCheckRefusesAKernelThatIgnoredTheArguments, testAKernelWithoutTheFeaturePasses
    #[cfg(unix)]
    #[test]
    fn the_check_refuses_a_kernel_that_ignored_the_arguments() {
        let proc = tempfile::tempdir().unwrap();
        let script = settings_check(proc.path().to_str().unwrap());
        assert_eq!(run(&script), (true, "passed\n".to_owned()), "none of the features");

        std::fs::create_dir_all(proc.path().join("sys/user")).unwrap();
        std::fs::create_dir_all(proc.path().join("sys/kernel")).unwrap();
        let write = |name: &str, value: &str| {
            let path = proc.path().join("sys").join(name.replace('.', "/"));
            std::fs::write(path, format!("{value}\n")).unwrap();
        };
        for (name, value) in SETTINGS {
            write(name, value);
        }
        assert_eq!(run(&script), (true, "passed\n".to_owned()));
        for (name, value) in SETTINGS {
            write(name, "15000");
            let said = format!("kernel setting {name} is '15000', not {value}\n");
            assert_eq!(run(&script), (false, said));
            write(name, value);
        }
    }

    // testTheCheckRefusesADockerDaemonWithoutSeccomp
    #[cfg(unix)]
    #[test]
    fn the_check_refuses_a_daemon_without_seccomp() {
        let proc = tempfile::tempdir().unwrap();
        std::fs::create_dir(proc.path().join("self")).unwrap();
        for (status, passes) in [
            ("Name:\tbash\nSeccomp:\t2\nSeccomp_filters:\t1\n", true),
            ("Name:\tbash\nSeccomp:\t0\nSeccomp_filters:\t0\n", false),
            ("Name:\tbash\n", false),
        ] {
            std::fs::write(proc.path().join("self/status"), status).unwrap();
            let (went_through, said) = run(&seccomp_check(proc.path().to_str().unwrap()));
            assert_eq!(went_through, passes, "{said}");
            assert_eq!(said == "passed\n", passes, "{said}");
            assert_eq!(said.contains("no seccomp profile"), !passes, "{said}");
        }
    }
}
