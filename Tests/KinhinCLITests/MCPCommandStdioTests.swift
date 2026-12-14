import Foundation
import KinhinKit
import XCTest

@testable import KinhinTestSupport

/// `kinhin mcp` over real pipes: a client keeps stdin open and waits for each
/// reply, so the built binary must answer without seeing end of file.
final class MCPCommandStdioTests: XCTestCase {
    /// Where SwiftPM put the `kinhin` binary: next to the test bundle.
    private var binary: URL {
        #if os(macOS)
            let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        #else
            let products = Bundle.main.bundleURL
        #endif
        return products.appendingPathComponent("kinhin")
    }

    func testAnswersEachRequestWhileStdinStaysOpen() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        // A leftover temp directory is harmless.
        defer { try? FileManager.default.removeItem(at: support) }

        let server = Process()
        server.executableURL = binary
        server.arguments = ["mcp"]
        server.environment = ProcessInfo.processInfo.environment.merging(
            ["KINHIN_SUPPORT_DIR": support.path, "KINHIN_TOKEN_STORE": "env"], uniquingKeysWith: { _, new in new })
        let input = Pipe()
        let output = Pipe()
        server.standardInput = input
        server.standardOutput = output
        server.standardError = FileHandle.nullDevice
        try server.runWithClearSignalMask()
        defer { if server.isRunning { server.terminate() } }

        for id in 1...2 {
            let request = #"{"jsonrpc":"2.0","id":\#(id),"method":"ping"}"# + "\n"
            try input.fileHandleForWriting.write(contentsOf: Data(request.utf8))
            let reply = try XCTUnwrap(
                readLine(from: output.fileHandleForReading, timeout: 30), "no reply to request \(id)")
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: reply) as? [String: Any])
            XCTAssertEqual(object["id"] as? Int, id)
            XCTAssertNotNil(object["result"])
        }

        try input.fileHandleForWriting.close()
        server.waitForExit()
        XCTAssertEqual(server.terminationStatus, 0)
    }

    /// The next line, or nil when none arrived in `timeout` seconds or the output ended first.
    private func readLine(from handle: FileHandle, timeout: TimeInterval) -> Data? {
        let deadline = Date(timeIntervalSinceNow: timeout)
        var line = Data()
        while Date() < deadline {
            var ready = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 100) > 0 else { continue }
            let chunk = handle.availableChunk()
            if chunk.isEmpty { return nil }
            line.append(chunk)
            if line.last == UInt8(ascii: "\n") { return line }
        }
        return nil
    }
}
