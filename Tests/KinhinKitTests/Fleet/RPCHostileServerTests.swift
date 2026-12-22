import XCTest

@testable import KinhinKit

/// Hostile clients against a real `RPCServer` on a real unix socket.
final class RPCHostileServerTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = try RPCHostile.shortDirectory()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: - Slow loris

    func testTricklingClientsAreDroppedAtTheRequestDeadlineAndFreeTheirSlots() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        // Long enough that no slot comes back while the test fills them: the setup below takes ~0.3 s on an idle
        // machine, but a loaded CI runner can stretch it, and a reclaimed slot would make the ping answerable.
        let deadline: TimeInterval = 4
        let server = try await RPCHostile.startServer(socket: socket, requestDeadline: deadline)
        defer { server.cancel() }

        // No connection can be dropped before `started + deadline`, the earliest any of them reaches its deadline.
        let started = Date()
        // The listen backlog is 8, so open them with a breath in between.
        var fds: [Int32] = []
        for _ in 0..<RPCServer.maxConcurrentConnections {
            fds.append(RPCHostile.connect(socket.path))
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(fds.allSatisfy { $0 >= 0 })
        let held = fds
        let stop = Locked(false)
        // One byte every 0.3 s: each read returns well inside SO_RCVTIMEO, so only an overall deadline ends it.
        let trickler = Thread {
            while !stop.withLock({ $0 }) {
                for fd in held { _ = RPCHostile.writeAll(fd, Data("x".utf8)) }
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        trickler.start()
        defer {
            stop.withLock { $0 = true }
            fds.forEach { close($0) }
        }
        // Ping until every slot is taken: a connection that is not yet accepted holds no slot, so the ping can answer
        // an undrained queue. Waiting for it to starve removes the guess about how fast the setup runs.
        let starveUntil = started.addingTimeInterval(deadline - 0.5)
        var starved = false
        while Date() < starveUntil, !starved {
            starved = !RPCHostile.pingWorks(socket, timeout: 0.5)
            if !starved { try await Task.sleep(for: .milliseconds(50)) }
        }
        XCTAssertTrue(starved, "all slots are taken, so the ping starves")

        let end = Date().addingTimeInterval(deadline + 4)
        var served = false
        while Date() < end, !served {
            served = RPCHostile.pingWorks(socket, timeout: 1)
            if !served { try await Task.sleep(for: .milliseconds(200)) }
        }
        XCTAssertTrue(served, "a legitimate ping must be served once the deadline reclaims the slots")
        let dropped = fds.filter { RPCHostile.readUntilClosed($0, timeout: 0.5).closed }
        XCTAssertEqual(dropped.count, fds.count, "every trickling client is dropped")
    }

    // MARK: - Peer check

    func testAConnectionWhosePeerCheckFailsIsDroppedUnanswered() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        let calls = Locked(0)
        let server = try await RPCHostile.startServer(
            socket: socket, peerCheck: { _ in false },
            handler: { request in
                calls.withLock { $0 += 1 }
                return RPCResponse(id: request.id, ok: true)
            })
        defer { server.cancel() }
        let fd = RPCHostile.connect(socket.path)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { close(fd) }
        RPCHostile.writeAll(fd, Data(#"{"id":1,"method":"ping"}"#.utf8 + [0x0A]))
        let reply = RPCHostile.readUntilClosed(fd, timeout: 2)
        XCTAssertTrue(reply.closed)
        XCTAssertTrue(reply.data.isEmpty, "a rejected peer gets no answer")
        XCTAssertEqual(calls.withLock { $0 }, 0, "the handler never runs for a rejected peer")
    }

    // MARK: - Hostile payloads

    func testHostilePayloadsGetAnErrorReplyOrACleanDropAndNeverHurtTheServer() async throws {
        let socket = dir.appendingPathComponent("d.sock")
        let calls = Locked(0)
        let server = try await RPCHostile.startServer(
            socket: socket, requestDeadline: 1.0,
            handler: { request in
                calls.withLock { $0 += 1 }
                return RPCResponse(id: request.id, ok: true)
            })
        defer { server.cancel() }

        let newline = Data([0x0A])
        let cases: [(String, Data)] = [
            ("pipelined garbage lines", Data("a\nb\n".utf8)),
            ("deep nesting", Data(repeating: 0x5B, count: 100_000) + newline),
            ("deep object nesting", Data(String(repeating: #"{"a":"#, count: 50_000).utf8) + newline),
            ("huge number", Data(#"{"id":1e999999999999,"method":"ping"}"#.utf8) + newline),
            ("huge integer", Data(#"{"id":99999999999999999999999999,"method":"ping"}"#.utf8) + newline),
            ("invalid utf8", Data([0xFF, 0xFE, 0xC0, 0x80, 0xED, 0xA0, 0x80]) + newline),
            ("nul bytes", Data(repeating: 0, count: 64) + newline),
            ("nul inside json", Data("{\"id\":1,\0\"method\":\"ping\"}".utf8) + newline),
            ("unterminated line", Data(#"{"id":1,"method":"ping""#.utf8)),
            ("over the line cap", Data(repeating: 0x20, count: 1_500_000)),
        ]
        for (name, payload) in cases {
            let fd = RPCHostile.connect(socket.path)
            XCTAssertGreaterThanOrEqual(fd, 0, name)
            RPCHostile.writeAll(fd, payload)
            let reply = RPCHostile.readUntilClosed(fd, timeout: 4)
            close(fd)
            XCTAssertTrue(reply.closed, "\(name): the server ends the connection")
            if !reply.data.isEmpty {
                let line = reply.data.prefix { $0 != 0x0A }
                let response = try? JSONDecoder().decode(RPCResponse.self, from: Data(line))
                XCTAssertEqual(response?.ok, false, "\(name): an error reply, never a success")
            }
            XCTAssertTrue(RPCHostile.pingWorks(socket), "\(name): the server still answers a ping")
        }
        // Only the pings the test itself sent ran the handler.
        XCTAssertEqual(calls.withLock { $0 }, cases.count)
    }
}
