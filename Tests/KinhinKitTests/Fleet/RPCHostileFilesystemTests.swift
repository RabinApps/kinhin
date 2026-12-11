import XCTest

@testable import KinhinKit

/// Hostile things planted where the daemon creates its socket, directory and lock.
final class RPCHostileFilesystemTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = try RPCHostile.shortDirectory()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func mode(_ url: URL) throws -> Int {
        try XCTUnwrap(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) & 0o777
    }

    // MARK: - serve

    func testASecondServeDoesNotStealALiveDaemonsSocket() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        let first = try await RPCHostile.startServer(socket: socket)
        defer { first.cancel() }
        let second = Task { try await RPCServer.serve(socketURL: socket) { RPCResponse(id: $0.id, ok: false) } }
        let outcome = await RPCHostile.outcome(of: second, within: 3)
        guard case .failure(let error)? = outcome else {
            return XCTFail("a second serve on a live socket must refuse, got \(String(describing: outcome))")
        }
        guard case RPCError.alreadyServing = error else { return XCTFail("wrong error \(error)") }
        let reply = try RPCClient(socketURL: socket).send(method: .ping, timeout: 2)
        XCTAssertTrue(reply.ok, "the first daemon still answers")
    }

    func testAStaleSocketFileIsReplaced() async throws {
        let stale = dir.appendingPathComponent("stale.sock")
        // Bound then closed: the file stays behind like a crashed daemon's.
        close(RPCHostile.bindListener(stale.path, listening: false))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stale.path))
        let server = try await RPCHostile.startServer(socket: stale)
        defer { server.cancel() }
        XCTAssertTrue(RPCHostile.pingWorks(stale))
    }

    func testASymlinkPlantedAtTheSocketPathIsRefusedAndItsTargetUntouched() async throws {
        let victim = dir.appendingPathComponent("victim")
        try Data("precious".utf8).write(to: victim)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: victim.path)
        let socket = dir.appendingPathComponent("d.sock")
        try FileManager.default.createSymbolicLink(at: socket, withDestinationURL: victim)
        let task = Task { try await RPCServer.serve(socketURL: socket) { RPCResponse(id: $0.id, ok: true) } }
        let outcome = await RPCHostile.outcome(of: task, within: 3)
        guard case .failure? = outcome else {
            return XCTFail("serve must fail on a symlink, got \(String(describing: outcome))")
        }
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "precious")
        XCTAssertEqual(try mode(victim), 0o644)
        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: socket.path), "the link stays")
    }

    func testADirectoryPlantedAtTheSocketPathIsNotDeleted() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        try FileManager.default.createDirectory(at: socket, withIntermediateDirectories: true)
        let precious = socket.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: precious)
        let task = Task { try await RPCServer.serve(socketURL: socket) { RPCResponse(id: $0.id, ok: true) } }
        let outcome = await RPCHostile.outcome(of: task, within: 3)
        guard case .failure? = outcome else {
            return XCTFail("serve must fail on a directory, got \(String(describing: outcome))")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: precious.path), "serve must not delete a directory tree")
    }

    func testASymlinkedSocketDirectoryIsRefusedAndItsTargetKeepsItsMode() async throws {
        let real = dir.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: real.path)
        let link = dir.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let socket = link.appendingPathComponent("d.sock")
        let task = Task { try await RPCServer.serve(socketURL: socket) { RPCResponse(id: $0.id, ok: true) } }
        let outcome = await RPCHostile.outcome(of: task, within: 3)
        guard case .failure? = outcome else { return XCTFail("serve must fail on a symlinked directory") }
        XCTAssertEqual(try mode(real), 0o755, "the symlink target must not be chmodded")
        XCTAssertFalse(FileManager.default.fileExists(atPath: real.appendingPathComponent("d.sock").path))
    }

    // MARK: - DaemonLock

    func testDaemonLockRefusesASymlinkAndLeavesItsTargetAlone() throws {
        let victim = dir.appendingPathComponent("victim")
        try Data("precious".utf8).write(to: victim)
        let lock = dir.appendingPathComponent("daemon.lock")
        try FileManager.default.createSymbolicLink(at: lock, withDestinationURL: victim)
        XCTAssertThrowsError(try DaemonLock.acquire(at: lock))
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "precious", "the victim must not be truncated")
    }
}
