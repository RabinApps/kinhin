import XCTest

@testable import KinhinKit

final class TaskSecretSweepTests: XCTestCase {
    func testSweepRemovesSecretsOfDeadRuns() throws {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let run = root.appendingPathComponent("run-dead", isDirectory: true)
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        // No owner.lock at all: sweep treats the run as dead.
        // Write a secret file.
        let secrets = run.appendingPathComponent(TaskSecretFiles.directoryName, isDirectory: true)
        try TaskSecretFiles.write(["TOKEN": "value"], to: secrets)
        XCTAssertTrue(FileManager.default.fileExists(atPath: secrets.path))

        TaskSecretFiles.sweep(root)

        XCTAssertFalse(FileManager.default.fileExists(atPath: secrets.path))
    }

    func testSweepKeepsSecretsOfLiveRuns() throws {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let run = root.appendingPathComponent("run-live", isDirectory: true)
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        // Hold the owner lock for the lifetime of this test so sweep sees a live run.
        let lock = try TaskSecretFiles.own(run)
        withExtendedLifetime(lock) {
            let secrets = run.appendingPathComponent(TaskSecretFiles.directoryName, isDirectory: true)
            try? TaskSecretFiles.write(["TOKEN": "value"], to: secrets)
            TaskSecretFiles.sweep(root)
            XCTAssertTrue(FileManager.default.fileExists(atPath: secrets.path))
        }
    }
}
