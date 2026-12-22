import Foundation

/// The parts of the Linux kernel a `strict` container's job is kept away from, because kernel bugs keep turning up
/// there and a CI job rarely needs them. The firewall's rules live in that kernel, so a bug there would remove them.
///
/// Docker does this with its seccomp profile. Apple `container` applies no seccomp, but each container has a kernel of
/// its own, so kernel arguments turn the features off: `/proc/sys` is read-only to the job, which cannot undo it.
/// Either way the running container is checked, and one without the limits is not used.
enum StrictKernelSurface {
    struct Setting: Sendable, Equatable {
        let name: String
        let value: String
        var path: String { "sys/" + name.replacingOccurrences(of: ".", with: "/") }
    }

    static let settings = [
        // No new user namespace: inside one a job holds CAP_NET_ADMIN and CAP_SYS_ADMIN, which strict dropped, and so
        // reaches nf_tables and the mount code.
        Setting(name: "user.max_user_namespaces", value: "0"),
        // No bpf() without CAP_BPF. 1 cannot be lowered again until the kernel restarts.
        Setting(name: "kernel.unprivileged_bpf_disabled", value: "1"),
        // No io_uring for anyone.
        Setting(name: "kernel.io_uring_disabled", value: "2"),
    ]

    /// `container run` arguments. The kernel itself applies `sysctl.*` before it starts the first process.
    static var kernelArguments: [String] {
        settings.flatMap { ["--kernel-arg", "sysctl.\($0.name)=\($0.value)"] }
    }

    /// Shell lines, run inside the container, that print the reason and exit 1 when the limits are not in force. A
    /// setting this kernel does not have belongs to a feature it does not have. `proc` is for tests.
    static func check(_ method: GuestFirewall.Method, proc: String = "/proc") -> String {
        switch method {
        case .initImage:
            return settings.map { setting in
                """
                if [ -e \(proc)/\(setting.path) ]; then
                  value=$(cat \(proc)/\(setting.path))
                  [ "$value" = \(setting.value) ] || { echo "kernel setting \(setting.name) is '$value', not \(setting.value)"; exit 1; }
                fi
                """
            }.joined(separator: "\n")
        case .helper:
            return """
                seccomp=
                while read -r key value; do
                  if [ "$key" = Seccomp: ]; then seccomp=$value; fi
                done < \(proc)/self/status
                [ "$seccomp" = 2 ] || { echo "the Docker daemon applies no seccomp profile (mode ${seccomp:-unknown}); remove seccomp-profile: unconfined from its settings"; exit 1; }
                """
        }
    }
}
