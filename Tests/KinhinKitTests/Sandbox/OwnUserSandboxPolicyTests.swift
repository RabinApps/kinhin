import XCTest

@testable import KinhinKit

/// The switch for sandboxes as the user's own account: off unless a file its owner alone can write says so.
final class OwnUserSandboxPolicyTests: XCTestCase {
    private var root: URL!
    private var policy: OwnUserSandboxPolicy!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("own-user-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // The test's own user stands in for root.
        let file = root.appendingPathComponent("kinhin/own-user-sandbox").path
        policy = OwnUserSandboxPolicy(file: file, owner: getuid())
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)  // scratch: a leftover is harmless
    }

    func testItIsOffUntilTurnedOnAndOffAgainAfterwards() throws {
        XCTAssertFalse(policy.isAllowed, "no file means off")
        try policy.set(allowed: true)
        XCTAssertTrue(policy.isAllowed)
        try policy.set(allowed: false)
        XCTAssertFalse(policy.isAllowed)
        try policy.set(allowed: false)
    }

    func testAFileOrFolderOthersCanWriteDoesNotCount() throws {
        try policy.set(allowed: true)
        let folder = (policy.file as NSString).deletingLastPathComponent
        XCTAssertEqual(chmod(policy.file, 0o666), 0)
        XCTAssertFalse(policy.isAllowed, "a file anyone can write")
        XCTAssertEqual(chmod(policy.file, 0o644), 0)
        XCTAssertTrue(policy.isAllowed)
        XCTAssertEqual(chmod(folder, 0o777), 0)
        XCTAssertFalse(policy.isAllowed, "a folder anyone can write lets the file be replaced")
        XCTAssertThrowsError(try policy.set(allowed: true), "and is not written into")
    }

    func testOtherContentsALinkOrAnotherOwnerDoNotCount() throws {
        try policy.set(allowed: true)
        try Data("yes".utf8).write(to: URL(fileURLWithPath: policy.file))
        XCTAssertFalse(policy.isAllowed, "only the exact contents")
        let real = root.appendingPathComponent("elsewhere")
        try Data(OwnUserSandboxPolicy.allowedContents.utf8).write(to: real)
        try FileManager.default.removeItem(atPath: policy.file)
        try FileManager.default.createSymbolicLink(atPath: policy.file, withDestinationPath: real.path)
        XCTAssertFalse(policy.isAllowed, "a link is not followed")
        try policy.set(allowed: true)
        XCTAssertTrue(policy.isAllowed, "writing replaces the link")
        XCTAssertEqual(try String(contentsOf: real, encoding: .utf8), OwnUserSandboxPolicy.allowedContents)
        XCTAssertFalse(OwnUserSandboxPolicy(file: policy.file, owner: getuid() + 1).isAllowed, "another owner's file")
    }

    func testOnlyTheOwnerChangesIt() {
        let other = OwnUserSandboxPolicy(file: policy.file, owner: getuid() + 1)
        XCTAssertThrowsError(try other.set(allowed: true))
        XCTAssertFalse(policy.isAllowed)
    }

    func testTheExecutorRunsNothingWhileItIsOff() async throws {
        let executor = SandboxTaskExecutor(
            shell: Shell(), workRoot: root.appendingPathComponent("work"), ownUser: policy)
        let request = TaskExecutionRequest(
            task: TaskDefinition(name: "a", run: "true", runtime: .sandboxed, isolation: .shared), runID: "r1",
            attempt: 1, environment: [:])
        do {
            _ = try await executor.start(request)
            XCTFail("a run started")
        } catch let error as TaskError {
            XCTAssertEqual(error, .sandbox(.ownUserOff))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("work").path))
    }
}
