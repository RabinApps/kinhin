import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Darwin)
    import Darwin

    /// The runner's network relay, against local sockets only: a fake resolver stands in for DNS where a test needs a
    /// name, and a fake dialer leads a "public" address to a local echo server, so nothing leaves this Mac.
    final class OutsideRunnerTunnelTests: XCTestCase {
        private let dialed = Locked<[String]>([])
        private var echo: EchoServer!
        private var tunnel: OutsideRunnerTunnel!

        override func setUpWithError() throws {
            echo = try EchoServer()
            let names: [String: [OutsideRunnerAddress]] = [
                "public.test": [.v4(0x0101_0101)],
                "both.test": [.v4(0x0101_0101), .v4(0x7f00_0001)],
                "lan.test": [.v4(0xc0a8_0105)],
                "metadata.test": [.v4(0xa9fe_a9fe)],
                "cgnat.test": [.v4(0x6440_0001)],
                "v6.test": [.v6(Array(repeating: 0, count: 15) + [1])],
                "mapped.test": [.v6(Array(repeating: 0, count: 10) + [0xff, 0xff, 127, 0, 0, 1])],
                "nothing.test": [],
            ]
            let (dialed, echoPort) = (dialed, echo.port)
            tunnel = try OutsideRunnerTunnel(
                vm: "kinhin-or-test",
                resolve: { host in
                    if let answer = names[host] { return answer }
                    if host.hasSuffix(".test") { throw POSIXError(.EHOSTUNREACH) }
                    // Literal addresses and `localhost`, which the system resolves without the network.
                    return try OutsideRunnerTunnel.systemResolve(host)
                },
                dial: { address, port in
                    dialed.withLock { $0.append("\(address):\(port)") }
                    return OutsideRunnerTunnel.systemDial(.v4(0x7f00_0001), echoPort)
                })
        }

        override func tearDown() {
            tunnel?.close()
            echo?.close()
        }

        private func connect() throws -> Int32 {
            guard let fd = OutsideRunnerTunnel.systemDial(.v4(0x7f00_0001), tunnel.port) else {
                throw POSIXError(.ECONNREFUSED)
            }
            var limit = timeval(tv_sec: 10, tv_usec: 0)
            _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
            return fd
        }

        /// The status line of the answer to `request`.
        private func ask(_ request: String) throws -> String {
            let fd = try connect()
            defer { _ = systemClose(fd) }
            XCTAssertTrue(OutsideRunnerFrame.writeAll(Data(request.utf8), to: fd))
            return Self.readLine(fd)
        }

        private static func readLine(_ fd: Int32) -> String {
            var bytes: [UInt8] = []
            var byte: UInt8 = 0
            while bytes.count < 200, read(fd, &byte, 1) == 1, byte != 10 { bytes.append(byte) }
            return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private func connectLine(_ authority: String) -> String {
            "CONNECT \(authority) HTTP/1.1\r\nHost: \(authority)\r\n\r\n"
        }

        func testItRefusesEveryPrivateAddressWhateverTheName() throws {
            for authority in [
                "127.0.0.1:443", "127.1:443", "2130706433:443", "0x7f000001:443", "[::1]:443",
                "[::ffff:127.0.0.1]:443", "[::ffff:7f00:1]:443", "0.0.0.0:443", "0:443", "localhost:443",
                "[fe80::1]:443", "169.254.169.254:443", "10.0.0.1:443", "172.16.5.4:443", "192.168.1.1:443",
                "100.64.0.1:443", "224.0.0.1:443", "[ff02::1]:443", "[fd00::1]:443", "[64:ff9b::a00:1]:443",
                "lan.test:443", "metadata.test:443", "cgnat.test:443", "v6.test:443", "mapped.test:443",
                // A name that answers with a public and a private address is refused as a whole.
                "both.test:443",
            ] {
                XCTAssertEqual(try ask(connectLine(authority)), "HTTP/1.1 403 Forbidden", authority)
            }
            XCTAssertEqual(dialed.withLock { $0 }, [])
        }

        func testItForwardsPort443Only() throws {
            for authority in ["public.test:22", "public.test:80", "public.test:8443", "1.1.1.1:22"] {
                XCTAssertEqual(try ask(connectLine(authority)), "HTTP/1.1 403 Forbidden", authority)
            }
            XCTAssertEqual(dialed.withLock { $0 }, [])
        }

        func testBadRequestsAreRefused() throws {
            XCTAssertEqual(try ask("GET http://public.test/ HTTP/1.1\r\n\r\n"), "HTTP/1.1 405 Method Not Allowed")
            XCTAssertEqual(try ask("CONNECT public.test HTTP/1.1\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask("CONNECT public.test:x HTTP/1.1\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask("CONNECT :443 HTTP/1.1\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask("CONNECT a\u{1}b:443 HTTP/1.1\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask("CONNECT public.test:443 SPDY/3\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask("hello\r\n\r\n"), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask(String(repeating: "A", count: 9000)), "HTTP/1.1 400 Bad Request")
            XCTAssertEqual(try ask(connectLine("missing.test:443")), "HTTP/1.1 502 Bad Gateway")
            XCTAssertEqual(try ask(connectLine("nothing.test:443")), "HTTP/1.1 502 Bad Gateway")
            XCTAssertEqual(dialed.withLock { $0 }, [])
        }

        func testItRelaysToAPublicAddressBothWays() throws {
            let fd = try connect()
            defer { _ = systemClose(fd) }
            // What a client sends right behind its request reaches the server too.
            XCTAssertTrue(OutsideRunnerFrame.writeAll(Data((connectLine("public.test:443") + "early ").utf8), to: fd))
            XCTAssertEqual(Self.readLine(fd), "HTTP/1.1 200 Connection Established")
            XCTAssertEqual(Self.readLine(fd), "")
            XCTAssertTrue(OutsideRunnerFrame.writeAll(Data("hello\n".utf8), to: fd))
            XCTAssertEqual(Self.readLine(fd), "early hello")
            XCTAssertEqual(dialed.withLock { $0 }, ["1.1.1.1:443"])
            // The client's end of the stream reaches the server, whose end comes back.
            XCTAssertEqual(shutdown(fd, SHUT_WR), 0)
            var byte: UInt8 = 0
            XCTAssertEqual(read(fd, &byte, 1), 0)
        }

        func testClosingCutsOpenConnectionsAndLeavesNothingRunning() async throws {
            let fd = try connect()
            defer { _ = systemClose(fd) }
            XCTAssertTrue(OutsideRunnerFrame.writeAll(Data(connectLine("public.test:443").utf8), to: fd))
            XCTAssertEqual(Self.readLine(fd), "HTTP/1.1 200 Connection Established")
            XCTAssertEqual(Self.readLine(fd), "")
            let idle = try connect()
            defer { _ = systemClose(idle) }
            XCTAssertFalse(tunnel.isFinished)
            tunnel.close()
            try await waitUntil { self.tunnel.isFinished }
            var byte: UInt8 = 0
            XCTAssertEqual(read(fd, &byte, 1), 0)
            // Cut, or never taken.
            XCTAssertEqual(Self.readLine(idle), "")
            XCTAssertNil(OutsideRunnerTunnel.systemDial(.v4(0x7f00_0001), tunnel.port))
        }

        func testItListensOnLoopbackOnly() throws {
            var address = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let fd = try connect()
            defer { _ = systemClose(fd) }
            _ = withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getpeername(fd, $0, &length) }
            }
            XCTAssertEqual(UInt32(bigEndian: address.sin_addr.s_addr), 0x7f00_0001)
            XCTAssertGreaterThanOrEqual(tunnel.port, 1024)
        }
    }

    /// Writes back each line it reads, prefixed by whatever came before it, and closes when its client does.
    final class EchoServer: Sendable {
        let port: UInt16
        private let fd: Int32
        private let closed = Locked(false)

        init() throws {
            fd = socket(AF_INET, SOCK_STREAM, 0)
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_addr.s_addr = in_addr_t(INADDR_LOOPBACK).bigEndian
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let fd = fd
            let ok = withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, length) == 0 && listen(fd, 8) == 0 && getsockname(fd, $0, &length) == 0
                }
            }
            guard ok else { throw POSIXError(.EADDRINUSE) }
            port = UInt16(bigEndian: address.sin_port)
            let closed = closed
            Thread.detachNewThread {
                while !closed.withLock({ $0 }) {
                    let client = accept(fd, nil, nil)
                    guard client >= 0 else { return }
                    Thread.detachNewThread {
                        var byte: UInt8 = 0
                        var line: [UInt8] = []
                        while read(client, &byte, 1) == 1 {
                            line.append(byte)
                            if byte == 10 {
                                _ = OutsideRunnerFrame.writeAll(Data(line), to: client)
                                line = []
                            }
                        }
                        _ = systemClose(client)
                    }
                }
            }
        }

        func close() {
            closed.withLock { $0 = true }
            _ = shutdown(fd, SHUT_RDWR)
            _ = systemClose(fd)
        }
    }
#endif
