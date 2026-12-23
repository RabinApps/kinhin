import Foundation
import XCTest

@testable import KinhinKit

/// One outside runner's directory in a scratch folder whose path has a space, as kinhin's support folder has.
struct OutsideRunnerScratch {
    static let uuid = "0b0a5c1e-3c1d-4b57-9d43-0a4f6f0d1a13"
    static let secret = "FAKE-oauth-secret-0123456789"
    static let bundle = bundle(secret: secret)

    static func bundle(secret: String) -> String {
        "{0b0a5c1e-3c1d-4b57-9d43-0a4f6f0d1a11}|{0b0a5c1e-3c1d-4b57-9d43-0a4f6f0d1a12}|{\(uuid)}|client-1|\(secret)"
    }

    let top: URL
    let base: URL
    let spec: OutsideRunner.Spec
    let layout: OutsideRunnerLayout
    var program: URL { top.appendingPathComponent("program", isDirectory: true) }
    var shares: OutsideRunnerShares { OutsideRunnerShares(layout: layout, runnerFolder: Self.uuid) }

    /// `id` names the VM too: a live test's must not have the fleet's prefix.
    init(
        id: String = "kinhin-or-test", image: String = "base-image", cpu: Int = 3, memoryMB: Int = 4096,
        diskGB: Int? = nil, tartPath: String? = nil, bootTimeout: Int = 30
    ) throws {
        let name = "kinhin-or-tests-\(UUID().uuidString)"
        top = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        base = top.appendingPathComponent("outside runners", isDirectory: true)
        spec = OutsideRunner.Spec(
            id: id, image: image, cpu: cpu, memoryMB: memoryMB, diskGB: diskGB, tartPath: tartPath,
            bootTimeout: bootTimeout, program: top.appendingPathComponent("program").path)
        try OutsideRunner.prepare(spec, in: base)
        layout = try OutsideRunnerLayout(directory: OutsideRunner.directory(for: spec.id, in: base))
    }

    /// What the runner does at the start of each step. Each new folder is made before the old one goes: Linux would
    /// otherwise give it the old one's inode, which is how a step is told from the one before.
    func makeStepFolders() throws {
        let manager = FileManager.default
        try manager.createDirectory(at: shares.runnerWork, withIntermediateDirectories: true)
        for name in OutsideRunnerRequest.shareNames {
            let folder = shares.runnerWork.appendingPathComponent(name)
            let fresh = shares.runnerWork.appendingPathComponent(".fresh-\(name)")
            try manager.createDirectory(at: fresh, withIntermediateDirectories: false)
            if manager.fileExists(atPath: folder.path) { try manager.removeItem(at: folder) }
            try manager.moveItem(at: fresh, to: folder)
        }
    }

    func share(_ name: String) -> OutsideRunnerRequest.Share {
        .init(name: name, path: "\(layout.linkedWork.path)/\(Self.uuid)/\(name)")
    }

    /// The `kinhin` built beside the tests; they are skipped where it was not.
    static func cli() throws -> URL {
        let cli = Bundle(for: OutsideRunnerRequestTests.self).bundleURL.deletingLastPathComponent()
            .appendingPathComponent("kinhin")
        guard FileManager.default.isExecutableFile(atPath: cli.path) else { throw XCTSkip("kinhin is not built") }
        return cli.resolvingSymlinksInPath()
    }

    func remove() {
        layout.removeLink()
        // Scratch; a leftover is harmless.
        try? FileManager.default.removeItem(at: top)
    }
}

/// Collects what a command printed.
final class CollectedOutput: StepOutput {
    private let data = Locked<[UInt8: Data]>([:])
    func write(_ chunk: Data, to stream: OutsideRunnerFrame.Stream) {
        data.withLock { $0[stream.rawValue, default: Data()].append(chunk) }
    }
    var stdout: Data { data.withLock { $0[1] ?? Data() } }
    var stderr: Data { data.withLock { $0[2] ?? Data() } }
    var text: String { String(decoding: stdout, as: UTF8.self) }
}

extension AtlassianTartFrontEnd {
    /// The front end over a Tart VM made with `tart` and `ssh`, as the helper makes it.
    init(
        spec: OutsideRunner.Spec, shares: OutsideRunnerShares, tart: any TartControlling,
        ssh:
            @escaping @Sendable (
                (any StepOutput)?
            ) -> any SSHExecuting, disk: OutsideRunnerDiskLimit,
        sweep: @escaping @Sendable () async throws -> Void = {},
        imageWindow: Duration = .seconds(120), sshWindow: Duration = .seconds(120), interval: Duration = .seconds(1),
        linuxSteps: Bool = OutsideRunner.servesLinuxSteps
    ) {
        var environment = TartStepEnvironment(
            id: spec.id, image: spec.image, cpu: spec.cpu, memoryMB: spec.memoryMB, diskGB: spec.diskGB,
            bootTimeout: spec.bootTimeout, tart: tart, ssh: ssh)
        environment.imageWindow = imageWindow
        environment.sshWindow = sshWindow
        environment.interval = interval
        self.init(
            spec: spec, shares: shares, environment: environment,
            tools: .init(
                disk: disk, sweep: sweep, interval: interval,
                serves: { $0 == .bitbucketLinuxTart ? linuxSteps : StepPairings.serves($0) }))
    }
}
