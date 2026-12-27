import Foundation

@testable import KinhinKit
@testable import KinhinTestSupport

/// A config, and queues to put before an engine that runs it.
struct DecisionScenario {
    var name: String
    /// Without the accounts.
    var config: String
    var accounts = ["{name: main, forge: gitea, scope: acme/api, instance: 'https://main.example.com'}"]
    var os = HostOS.macOS
    /// What a job may ask for in `runs-on:`, with spaces between the labels.
    var labels: [String]
    var repositories = ["acme/api"]
    /// Accounts whose server cannot hold a runner to one job.
    var oldServers: Set<String> = []
    /// Tart images that run Linux, by the name of the VM.
    var linuxImages: Set<String> = []
    var freeDiskGB = 1000

    var yaml: String { "accounts: [\(accounts.joined(separator: ", "))]\nimage_updates: {mode: off}\n\(config)\n" }
}

/// An account whose queue the scenario fills.
struct ScenarioForge: Forge {
    let entry: AccountConfig
    let jobs: [ForgeJob]
    let limitsRunners: Bool

    var id: ForgeID { entry.forge }
    var name: String { entry.forge.rawValue }
    var account: String { entry.name }
    var credentials: ForgeCredentials {
        .gitea(token: "t", scope: entry.scope, instance: "https://\(entry.name).example.com")
    }
    var labels: [String] { ["kinhin"] }
    var registration: ForgeRegistration { .sharedLongLived }
    var exitSemantics: ForgeExitSemantics { .idleGrace }
    var removesOneJobRunners: Bool { true }
    var runnersLimitedToOneJob: Bool? { limitsRunners }
    var oneJobDependsOnRelease: Bool { true }

    func registrationURL() -> String { "https://\(entry.name).example.com" }
    func mintRegistrationToken() async throws -> String { "t" }
    func registrationTokens(runnerNames: [String], labels: [String]) async throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: runnerNames.map { ($0, "t") })
    }
    func runners() async throws -> [ForgeRunner] { [] }
    func deleteRunner(id: String) async throws {}
    func queuedJobs() async throws -> [ForgeJob] { jobs }
    func runningJobs() async throws -> [ForgeJob] { [] }
}

extension DecisionDice {
    /// Up to six jobs with some of the scenario's labels. A few have no id, no date or no repository, as on some forges.
    mutating func jobs(of scenario: DecisionScenario, account: Int) -> [ForgeJob] {
        (0..<roll(0..<7)).map { index in
            let hasID = chance(85)
            let created = Self.epoch.addingTimeInterval(TimeInterval(account * 1000 + index * 37 % 11 * 60))
            return ForgeJob(
                name: "job \(index)", runnerName: nil, repository: chance(92) ? pick(scenario.repositories) : nil,
                labels: chance(95) ? pick(scenario.labels).split(separator: " ").map(String.init) : nil,
                correlation: JobCorrelation(
                    jobID: hasID ? "\(account)\(index)" : nil, workflow: chance(50) ? "Nightly" : nil,
                    enqueuedAt: chance(85) ? created : nil))
        }
    }
}

extension DecisionCorpus {
    static let host = HostResources(logicalCores: 64, memoryGB: 128, freeDiskGB: 1000, arm64: true)

    /// `engine.jsonl`: what a new engine did in its first pass, for each scenario with `count` sets of queues.
    static func passes(of scenarios: [DecisionScenario], each count: Int, in directory: URL) async throws -> String {
        var text = ""
        for (number, scenario) in scenarios.enumerated() {
            var dice = DecisionDice(seed: UInt64(number))
            for _ in 0..<count {
                let line: [String: Any] = [
                    "name": scenario.name, "config": scenario.yaml, "os": scenario.os == .macOS ? "macos" : "linux",
                    "oldServers": scenario.oldServers.sorted(), "linuxImages": scenario.linuxImages.sorted(),
                    "freeDiskGB": scenario.freeDiskGB,
                    "trace": try await pass(of: scenario, with: &dice, in: directory),
                ]
                let data = try JSONSerialization.data(
                    withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes])
                text += String(decoding: data, as: UTF8.self) + "\n"
            }
        }
        return text
    }

    private static func pass(
        of scenario: DecisionScenario, with dice: inout DecisionDice, in directory: URL
    ) async throws -> [[String: Any]] {
        let config = try ConfigLoader.parse(
            scenario.yaml,
            host: HostFacts(
                os: scenario.os, arch: scenario.os == .macOS ? .arm64 : .x86_64, memoryGB: host.memoryGB,
                osVersion: .init(majorVersion: 26, minorVersion: 0, patchVersion: 0)))
        let recorder = try DecisionRecorder(directory: directory)
        let tart = FakeTart()
        for name in [config.image] + config.images.map(\.name) {
            tart.seed(TartVM(name: name, source: "local", status: "stopped"))
        }
        let shell = ContainerFakingShell()
        shell.setImages(
            (config.container?.effectivePools.map(\.image) ?? []) + [config.docker?.image].compactMap { $0 })
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, lifecycleDrainTimeout: .milliseconds(100), spawnStagger: .zero)
        // What is free later may be less than what the engine began with.
        dependencies.hostProbe = {
            HostResources(
                logicalCores: host.logicalCores, memoryGB: host.memoryGB, freeDiskGB: scenario.freeDiskGB, arm64: true)
        }
        dependencies.isMacOSHost = scenario.os == .macOS
        dependencies.containerCLIExists = { _ in true }
        dependencies.dockerCLIExists = { _ in true }
        dependencies.isMacOSGuest = { [linux = scenario.linuxImages] in !linux.contains($0) }
        dependencies.decisions = recorder
        let state = directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        let store = FleetStore(directory: state)
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: store, ssh: FakeSSH(),
            host: HostResources(
                logicalCores: host.logicalCores, memoryGB: host.memoryGB, freeDiskGB: host.freeDiskGB,
                arm64: scenario.os == .macOS),
            containerShell: shell, dependencies: dependencies)
        let forges = config.accounts.enumerated().map { index, entry in
            ScenarioForge(
                entry: entry, jobs: dice.jobs(of: scenario, account: index + 1),
                limitsRunners: !scenario.oldServers.contains(entry.name))
        }
        engine.forgeState.withLock { state in
            state.byPlatform = Dictionary(uniqueKeysWithValues: forges.map { ($0.account, $0) })
        }
        try await engine.reconcileOnce()
        let text = try String(contentsOf: recorder.url, encoding: .utf8)
        await engine.detachKeepingInstances()
        return try text.split(separator: "\n").compactMap { line in
            let line = try JSONSerialization.jsonObject(with: Data(line.utf8))
            // The plan and the disk have a time and random names in them, and `plans.jsonl` has such decisions.
            guard var line = line as? [String: Any], var body = line["body"] as? [String: Any],
                let kind = line["kind"] as? String, ["queue", "start", "skip"].contains(kind)
            else { return nil }
            body["id"] = nil
            if kind == "start", let labels = body["labels"] as? [String] {
                // Swift names the architecture this test was built for, not the one of the scenario.
                body["labels"] = labels.filter { !["arm64", "x64"].contains($0) }
            }
            if kind == "queue", let placed = body["placed"] as? [[String: Any]] {
                // `placement:` gives a job the labels of its pool, and a job without an id is named by them.
                body["placed"] = placed.map { place in
                    var place = place
                    place["id"] = (place["id"] as? String)?.replacingOccurrences(of: ",x64", with: "")
                        .replacingOccurrences(of: "arm64,", with: "")
                    return place
                }
            }
            line["body"] = body
            return line
        }
    }
}
