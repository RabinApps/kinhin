import Foundation
import XCTest

@testable import KinhinKit

/// `tart run` against a stand-in that fails as Softnet does when macOS refuses its network.
final class TartNetworkRetryTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    // Scratch; a leftover is harmless.
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// Every start adds a line to `starts`; the first `refusals` of them end with `message`.
    private func controller(refusals: Int, message: String) throws -> TartController {
        let tart = folder.appendingPathComponent("tart")
        let script = """
            #!/bin/bash
            # Asked for its options first.
            case " $* " in *" --net-softnet "*) ;; *) exit 0 ;; esac
            echo start >>'\(folder.path)/starts'
            if [ "$(wc -l <'\(folder.path)/starts')" -le \(refusals) ]; then echo '\(message)' >&2; exit 1; fi
            exec sleep 0.2
            """
        try Data(script.utf8).write(to: tart)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tart.path)
        var controller = try TartController(configuredPath: tart.path, softnet: true)
        controller.networkWindow = .seconds(20)
        return controller
    }

    private func starts() throws -> Int {
        try String(contentsOf: folder.appendingPathComponent("starts"), encoding: .utf8).split(separator: "\n").count
    }

    private let refused = "failed to create vmnet network 192.168.67.104/29: vmnet returned an error status: Failure"

    func testARefusedNetworkIsTriedAgain() async throws {
        try await controller(refusals: 2, message: refused).run(name: "vm", mounts: [])
        XCTAssertEqual(try starts(), 3)
    }

    func testItGivesUpAndSaysWhy() async throws {
        do {
            try await controller(refusals: 99, message: refused).run(name: "vm", mounts: [])
            XCTFail("a VM without a network was started")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("container network list"), "\(error)")
        }
        XCTAssertEqual(try starts(), TartController.networkAttempts)
    }

    func testAnotherFailureIsNotRepeated() async throws {
        try await controller(refusals: 99, message: "The number of VMs exceeds the system limit")
            .run(name: "vm", mounts: [])
        XCTAssertEqual(try starts(), 1)
    }
}
