import XCTest

@testable import KinhinKit

/// A rogue daemon answering a real `RPCClient`.
final class RPCHostileClientTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = try RPCHostile.shortDirectory()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    /// Listens on `path`; for each connection reads the request line, then runs `behave` with the descriptor.
    private func rogueServer(at path: String, behave: @escaping @Sendable (Int32) -> Void) -> Int32 {
        let listener = RPCHostile.bindListener(path)
        let thread = Thread {
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }
            _ = RPCServer.readLine(fd: client)
            behave(client)
            close(client)
        }
        thread.start()
        return listener
    }

    func testAnEndlessResponseIsCutOffAtTheCapLongBeforeTheDeadline() {
        let path = dir.appendingPathComponent("r.sock").path
        let listener = rogueServer(at: path) { fd in
            let junk = Data(repeating: 0x41, count: 65536)
            while RPCHostile.writeAll(fd, junk) {}
        }
        defer { close(listener) }
        let client = RPCClient(socketURL: URL(fileURLWithPath: path), maxResponseBytes: 1_000_000)
        let start = Date()
        XCTAssertThrowsError(try client.send(method: .ping, timeout: 8)) { error in
            guard case RPCError.responseTooLarge = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4, "the cap, not the deadline, ends it")
    }

    func testATricklingResponseStopsAtTheTotalDeadline() {
        let path = dir.appendingPathComponent("t.sock").path
        let listener = rogueServer(at: path) { fd in
            for _ in 0..<60 {
                if !RPCHostile.writeAll(fd, Data("x".utf8)) { return }
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        defer { close(listener) }
        let start = Date()
        XCTAssertThrowsError(try RPCClient(socketURL: URL(fileURLWithPath: path)).send(method: .ping, timeout: 1.5))
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testALargeLegitimateResponseStillArrives() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        let big = Data(repeating: 0x42, count: 3_000_000)
        let server = try await RPCHostile.startServer(
            socket: socket, handler: { RPCResponse(id: $0.id, ok: true, payload: big) })
        defer { server.cancel() }
        let reply = try RPCClient(socketURL: socket).send(method: .ping, timeout: 10)
        XCTAssertEqual(reply.payload, big)
    }
}
