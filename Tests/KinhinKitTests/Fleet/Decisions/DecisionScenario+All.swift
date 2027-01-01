@testable import KinhinKit

extension DecisionScenario {
    private static let pools = """
        container:
          image: ci
          pools:
            small: {cpus: 2, memory_gb: 4, labels: [small], max: 2}
            big: {cpus: 8, memory_gb: 16, labels: [big, gpu]}
        """
    private static let twoAccounts = [
        "{name: main, forge: gitea, scope: acme/api, instance: 'https://main.example.com'}",
        "{name: org, forge: gitea, scope: acme, instance: 'https://org.example.com'}",
    ]
    /// The runner labels that lead to one pool from anywhere.
    private static let markers = ["kinhin-container", "kinhin-container-small", "kinhin-container-big"]
    /// VMs of which this Mac holds two, also when half of it is for containers. macOS runs no more, which Swift does not
    /// know: with smaller ones it plans a third, and shares out the rest otherwise.
    private static let vm = "vm: {cpu: 24, memory_gb: 48}"
    private static let halfVM = "vm: {cpu: 12, memory_gb: 24}"
    private static let containerLabels = [
        "kinhin", "kinhin-container", "small", "big", "big gpu", "gpu", "kinhin linux", "small big", "elsewhere",
    ]

    /// Every way a config can send a job somewhere, on a Mac and on Linux.
    static let all: [DecisionScenario] = docker + vms + containers + mixed + refused + sized

    private static let docker: [DecisionScenario] = [
        .init(
            name: "strict docker", config: "docker: {image: ci, max_slots: 4}", os: .linux,
            labels: ["kinhin", "kinhin-docker", "self-hosted linux", "elsewhere"]),
        .init(
            name: "shared docker", config: "isolation: shared\nrunners_per_vm: 3\ndocker: {image: ci, max_slots: 4}",
            os: .linux, labels: ["kinhin", "kinhin-docker"]),
        .init(
            name: "docker with a floor",
            config: "isolation: none\nmin_runners: 1\nmax_runners: 5\ndocker: {image: ci, max_slots: 8, min_idle: 2}",
            os: .linux, labels: ["kinhin"]),
        .init(
            name: "docker for two accounts",
            config: "max_runners: 6\ndocker: {image: ci, max_slots: 6, cpus: 3, memory_gb: 6}\n"
                + "projects:\n  - {pattern: acme/web, isolation: shared}",
            accounts: twoAccounts, os: .linux, labels: ["kinhin", "kinhin-docker"],
            repositories: ["acme/api", "acme/web"]),
        .init(
            name: "docker on a full disk", config: "max_runners: 6\ndocker: {image: ci, max_slots: 6}", os: .linux,
            labels: ["kinhin"], freeDiskGB: 45),
    ]

    private static let vms: [DecisionScenario] = [
        .init(
            name: "strict vms", config: "image: base\n\(vm)\nmax_runners: 4",
            labels: ["kinhin", "self-hosted macos"]),
        .init(
            name: "more than two macos vms", config: "image: base\nmax_runners: 4",
            labels: ["kinhin", "self-hosted macos"]),
        .init(
            name: "shared vms",
            config: "isolation: shared\nimage: base\n\(vm)\nrunners_per_vm: 2\nmax_runners: 4\n"
                + "tart_softnet: true\nrunner_sandbox: true",
            labels: ["kinhin", "self-hosted macos"]),
        .init(
            name: "vms with images",
            config: "isolation: shared\nimage: base\n\(vm)\nmax_runners: 4\nlabels: [self-hosted, macos]\n"
                + "images:\n  - {name: xcode, labels: [xcode]}\n  - {name: xcode-beta, labels: [xcode, beta]}",
            labels: ["self-hosted macos", "xcode", "xcode beta", "beta", "macos xcode"]),
        .init(
            name: "linux vms",
            config: "image: base\nbase_image: 'ghcr.io/cirruslabs/ubuntu:latest'\nvm: {cpu: 2, memory_gb: 4}\n"
                + "max_runners: 4",
            labels: ["kinhin", "linux"], linuxImages: ["base"]),
        .init(
            name: "vms with a floor",
            config: "isolation: shared\nimage: base\n\(vm)\nimage_min_idle: 1\nmax_runners: 3",
            accounts: twoAccounts, labels: ["kinhin"], repositories: ["acme/api", "acme/web"]),
        .init(
            name: "warm vms", config: "isolation: shared\nimage: base\n\(vm)\nwarm_pool: 1\nmax_runners: 3",
            labels: ["kinhin"]),
    ]

    private static let containers: [DecisionScenario] = [
        .init(
            name: "one container pool",
            config: "isolation: shared\nmax_runners: 5\nruntimes: {default: appleContainer}\n"
                + "container: {image: ci, cpus: 2, memory_gb: 4, labels: [linux]}",
            labels: ["kinhin", "kinhin-container", "linux", "elsewhere"]),
        .init(
            name: "named container pools",
            config: "isolation: shared\nmax_runners: 6\nruntimes: {default: appleContainer}\n\(pools)",
            labels: containerLabels),
        .init(
            name: "strict container pools",
            config: "max_runners: 6\nruntimes: {default: appleContainer}\n\(pools)", accounts: twoAccounts,
            labels: containerLabels, repositories: ["acme/api", "acme/web"]),
        .init(
            name: "a pool that is off",
            config: "isolation: shared\nmax_runners: 6\nruntimes: {default: appleContainer}\n"
                + "container:\n  image: ci\n  pools:\n    small: {cpus: 2, memory_gb: 4, labels: [small]}\n"
                + "    big: {cpus: 8, memory_gb: 16, labels: [big], enabled: false}",
            labels: ["kinhin", "small", "big"]),
        .init(
            name: "a pool with more access",
            config: "max_runners: 6\nruntimes: {default: appleContainer}\n"
                + "container:\n  image: ci\n  pools:\n    small: {cpus: 2, memory_gb: 4, labels: [small]}\n"
                + "    wide: {cpus: 4, memory_gb: 8, labels: [wide], flags: ['--ssh']}",
            labels: ["kinhin", "small", "wide"]),
    ]

    private static let mixed: [DecisionScenario] = [
        .init(
            name: "routes by repository and workflow",
            config: "isolation: shared\nimage: base\n\(halfVM)\nmax_runners: 8\n\(pools)\n"
                + "runtimes:\n  default: tart\n  budget: {tart: 0.5, appleContainer: 0.5}\n  routes:\n"
                + "    - {pattern: acme/web, runtime: appleContainer}\n"
                + "    - {pattern: 'acme/api@Nightly', runtime: appleContainer}",
            accounts: twoAccounts, labels: markers + ["kinhin", "elsewhere", "self-hosted macos"],
            repositories: ["acme/api", "acme/web", "acme/docs"]),
        .init(
            name: "labels of another pool",
            config: "isolation: shared\nimage: base\n\(halfVM)\nmax_runners: 12\n\(pools)\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}",
            labels: containerLabels),
        .init(
            name: "borrowed room",
            config: "isolation: shared\nimage: base\nvm: {cpu: 16, memory_gb: 40}\nmax_runners: 12\n"
                + "container: {image: ci, cpus: 8, memory_gb: 16}\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.3}, borrow_idle: true}",
            labels: ["kinhin", "kinhin-container"]),
        .init(
            name: "general names",
            config:
                "isolation: shared\nimage: base\n\(halfVM)\nmax_runners: 6\nlabels: [self-hosted, macos]\n\(pools)\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}\n"
                + "placement: {enabled: true, sizes: {large: {cpus: 8}}}",
            labels: markers + ["kinhin", "kinhin-macos", "kinhin-linux", "kinhin-large", "self-hosted macos"]),
        .init(
            name: "strict vms and containers",
            config:
                "image: base\n\(halfVM)\nmax_runners: 6\ncontainer: {image: ci, cpus: 2, memory_gb: 4, labels: [linux]}\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}",
            accounts: twoAccounts, labels: ["kinhin", "kinhin-container", "self-hosted macos"],
            repositories: ["acme/api", "acme/web"]),
        .init(
            name: "the machine itself",
            config: "isolation: shared\nimage: base\nmax_runners: 5\n"
                + "runtimes:\n  default: tart\n  routes:\n"
                + "    - {pattern: 'acme/api@Nightly', runtime: host, consent: true, isolation: none}",
            labels: ["kinhin", "kinhin-host", "self-hosted macos"]),
    ]

    private static let refused: [DecisionScenario] = [
        .init(
            name: "docker on a mac",
            config: "image: base\n\(vm)\nmax_runners: 5\ndocker: {image: ci, max_slots: 4}\nruntimes: {default: tart}",
            labels: ["kinhin", "kinhin-docker"]),
        .init(
            name: "an old server and vms", config: "image: base\n\(vm)\nmax_runners: 4", accounts: twoAccounts,
            labels: ["kinhin"], repositories: ["acme/api", "acme/web"], oldServers: ["main"]),
        .init(
            name: "an old server and containers",
            config: "image: base\n\(halfVM)\nmax_runners: 6\ncontainer: {image: ci, cpus: 2, memory_gb: 4}\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}",
            accounts: twoAccounts, labels: ["kinhin", "kinhin-container"], repositories: ["acme/api", "acme/web"],
            oldServers: ["main"]),
        .init(
            name: "an old server and docker", config: "max_runners: 4\ndocker: {image: ci, max_slots: 4}",
            os: .linux, labels: ["kinhin"], oldServers: ["main"]),
        .init(
            name: "a server nearby",
            config: "max_runners: 4\ndocker: {image: ci, max_slots: 4}",
            accounts: [
                "{name: main, forge: gitea, scope: acme/api, instance: 'http://10.0.0.1:3000', "
                    + "allow_insecure_http: true}"
            ],
            os: .linux, labels: ["kinhin"]),
        .init(
            name: "bitbucket in vms", config: "image: base\n\(vm)\nmax_runners: 4",
            accounts: ["{name: main, forge: bitbucket, scope: acme/api}", twoAccounts[1]],
            labels: ["kinhin"], repositories: ["acme/api", "acme/web"]),
        .init(
            name: "a floor of runners where strict starts none",
            config: "min_runners: 2\nmax_runners: 4\ndocker: {image: ci, max_slots: 4}\n"
                + "runtimes: {default: docker}",
            labels: ["kinhin"]),
        .init(
            name: "bitbucket in docker", config: "max_runners: 4\ndocker: {image: ci, max_slots: 4}",
            accounts: ["{name: main, forge: bitbucket, scope: acme/api}", twoAccounts[1]],
            os: .linux, labels: ["kinhin"], repositories: ["acme/api", "acme/web"]),
    ]

    /// `job_resources:`: jobs that ask for their own CPUs and memory, also in the spellings of other forges.
    private static let sized: [DecisionScenario] = [
        .init(
            name: "sizes in docker",
            config: "max_runners: 6\ndocker: {image: ci, max_slots: 6, cpus: 2, memory_gb: 4}\n"
                + "job_resources: {enabled: true, max_cpus: 40}",
            accounts: twoAccounts, os: .linux,
            labels: [
                "kinhin", "kinhin kinhin-cpu-8 kinhin-memory-16gb", "kinhin kinhin_cpu_1", "kinhin kinhin.memory.32gb",
                "kinhin kinhin-cpu-32", "kinhin kinhin-cpu-41", "kinhin kinhin-cpu-8 kinhin-cpu-4",
                "kinhin kinhin-memory-16",
            ], repositories: ["acme/api", "acme/web"]),
        .init(
            name: "sizes in vms and containers",
            config: "isolation: shared\nimage: base\n\(halfVM)\nmax_runners: 6\n\(pools)\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}\njob_resources: {enabled: true}",
            labels: [
                "kinhin", "kinhin kinhin-cpu-4", "kinhin kinhin-cpu-2", "kinhin kinhin-memory-24gb",
                "kinhin-container-small kinhin-cpu-4 kinhin-memory-8gb", "kinhin-container-big kinhin-cpu-30",
                "kinhin-container-big kinhin-memory-1gb", "kinhin-container-big",
            ]),
        .init(
            name: "sizes and general names",
            config: "isolation: shared\nimage: base\n\(halfVM)\nmax_runners: 6\n\(pools)\n"
                + "runtimes: {default: tart, budget: {appleContainer: 0.5}}\n"
                + "placement: {enabled: true}\njob_resources: {enabled: true}",
            labels: [
                "kinhin", "kinhin kinhin-cpu-6", "kinhin-linux kinhin-cpu-2 kinhin-memory-4gb",
                "kinhin-macos kinhin-memory-16gb", "kinhin kinhin-cpu-60",
            ]),
    ]
}
