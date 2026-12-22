import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// The relay's unix socket, which the runner reaches from its own network on Linux: the same requests and checks as on
/// its port, and a socket file only its owner can reach.
final class OutsideRunnerTunnelUnixSocketTests: XCTestCase {
    private let dialed = Locked<[String]>([])
    private var echo: EchoServer!
    private var top: URL!
    private var tunnel: OutsideRunnerTunnel?

    /// Short, since a socket's path has to fit its address.
    private var socketPath: URL { top.appendingPathComponent("control/relay") }

    override func setUpWithError() throws {
        echo = try EchoServer()
        top = URL(fileURLWithPath: "/tmp").appendingPathComponent("kinhin-relay-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: top, withIntermediateDirectories: true)
    }

    override func tearDown() {
        tunnel?.close()
        echo?.close()
        try? FileManager.default.removeItem(at: top)  // scratch folder; a leftover is harmless
    }

    private func makeTunnel() throws -> OutsideRunnerTunnel {
        let names: [String: [OutsideRunnerAddress]] = [
            "public.test": [.v4(0x0101_0101)],
            "lan.test": [.v4(0xc0a8_0105)],
        ]
        let (dialed, echoPort) = (dialed, echo.port)
        let made = try OutsideRunnerTunnel(
            vm: "kinhin-or-test", unixSocket: socketPath,
            resolve: { host in
                if let answer = names[host] { return answer }
                if host.hasSuffix(".test") { throw POSIXError(.EHOSTUNREACH) }
                // A literal address, which the system resolves without the network.
                return try OutsideRunnerTunnel.systemResolve(host)
            },
            dial: { address, port in
                dialed.withLock { $0.append("\(address):\(port)") }
                return OutsideRunnerTunnel.systemDial(.v4(0x7f00_0001), echoPort)
            })
        tunnel = made
        return made
    }

    private func dialSocket() throws -> Int32 {
        let fd = try OutsideRunnerFrame.withAddress(socketPath.path) { connect($0, $1, $2) }
        var limit = timeval(tv_sec: 10, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        return fd
    }

    private static func readLine(_ fd: Int32) -> String {
        var bytes: [UInt8] = []
        var byte: UInt8 = 0
        while bytes.count < 200, read(fd, &byte, 1) == 1, byte != 10 { bytes.append(byte) }
        return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func connectLine(_ authority: String) -> String {
        "CONNECT \(authority) HTTP/1.1\r\nHost: \(authority)\r\n\r\n"
    }

    private static func mode(_ url: URL) -> mode_t {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return 0 }
        return info.st_mode & 0o777
    }

    func testItRelaysAConnectionOnTheSocketToAPublicAddress() throws {
        _ = try makeTunnel()
        let fd = try dialSocket()
        defer { _ = systemClose(fd) }
        XCTAssertTrue(OutsideRunnerFrame.writeAll(Data(Self.connectLine("public.test:443").utf8), to: fd))
        XCTAssertEqual(Self.readLine(fd), "HTTP/1.1 200 Connection Established")
        XCTAssertEqual(Self.readLine(fd), "")
        XCTAssertTrue(OutsideRunnerFrame.writeAll(Data("hello\n".utf8), to: fd))
        XCTAssertEqual(Self.readLine(fd), "hello")
        XCTAssertEqual(dialed.withLock { $0 }, ["1.1.1.1:443"])
    }

    func testItRefusesAPrivateAddressAndAnotherPortOnTheSocket() throws {
        _ = try makeTunnel()
        for (authority, status) in [
            ("lan.test:443", "HTTP/1.1 403 Forbidden"), ("127.0.0.1:443", "HTTP/1.1 403 Forbidden"),
            ("public.test:22", "HTTP/1.1 403 Forbidden"), ("missing.test:443", "HTTP/1.1 502 Bad Gateway"),
        ] {
            let fd = try dialSocket()
            defer { _ = systemClose(fd) }
            XCTAssertTrue(OutsideRunnerFrame.writeAll(Data(Self.connectLine(authority).utf8), to: fd))
            XCTAssertEqual(Self.readLine(fd), status, authority)
        }
        XCTAssertEqual(dialed.withLock { $0 }, [])
    }

    func testTheSocketIsOwnerOnlyAndGoesWithTheRelay() async throws {
        let relay = try makeTunnel()
        XCTAssertEqual(Self.mode(socketPath), 0o600)
        XCTAssertEqual(Self.mode(socketPath.deletingLastPathComponent()), 0o700)
        // Its port is still there.
        let viaPort = try XCTUnwrap(OutsideRunnerTunnel.systemDial(.v4(0x7f00_0001), relay.port))
        _ = systemClose(viaPort)
        relay.close()
        try await waitUntil { relay.isFinished }
        XCTAssertFalse(FileManager.default.fileExists(atPath: socketPath.path))
    }

    func testAStaleSocketIsReplaced() throws {
        try FileManager.default.createDirectory(
            at: socketPath.deletingLastPathComponent(), withIntermediateDirectories: true)
        // A socket nobody listens on any more, as a killed helper leaves it.
        let stale = try OutsideRunnerFrame.withAddress(socketPath.path, systemBind)
        _ = systemClose(stale)
        XCTAssertTrue(FileManager.default.fileExists(atPath: socketPath.path))
        _ = try makeTunnel()
        let fd = try dialSocket()
        defer { _ = systemClose(fd) }
        XCTAssertTrue(OutsideRunnerFrame.writeAll(Data(Self.connectLine("lan.test:443").utf8), to: fd))
        XCTAssertEqual(Self.readLine(fd), "HTTP/1.1 403 Forbidden")
    }

    func testAFileThatIsNoSocketIsRefusedAndKept() throws {
        try FileManager.default.createDirectory(
            at: socketPath.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: socketPath)
        XCTAssertThrowsError(try makeTunnel()) { error in
            XCTAssertTrue("\(error.localizedDescription)".contains("in the way"), "\(error)")
        }
        XCTAssertEqual(try Data(contentsOf: socketPath), Data("mine".utf8))
    }

    func testAFolderThatIsALinkIsRefused() throws {
        let elsewhere = top.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: socketPath.deletingLastPathComponent(), withDestinationURL: elsewhere)
        XCTAssertThrowsError(try makeTunnel())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path), [])
    }
}
