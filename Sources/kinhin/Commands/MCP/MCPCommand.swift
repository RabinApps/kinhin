import Foundation
import KinhinKit

/// `kinhin mcp` — the MCP server on stdio: one JSON-RPC message per line in,
/// one compact line out. Stdout carries protocol messages only, so the server
/// never prints prose (its one startup note goes to stderr) — which is also
/// why every tool reuses a command's non-printing core instead of running the
/// command itself.
///
/// The client closing stdin ends the loop. Ctrl-C falls to the default SIGINT
/// disposition: KinhinCLI runs this command without the interrupt bridge,
/// because a cooperative cancel cannot interrupt a blocked stdin read.
enum MCPCommand {
    static func run(_ args: [String]) async throws {
        guard args.dropFirst().isEmpty else {
            fail("usage: kinhin mcp — no arguments; the server speaks JSON-RPC on stdin/stdout", exit: .usage)
        }
        printError("kinhin mcp: serving \(MCPTool.all.count) tools on stdio (JSON-RPC over stdin/stdout)")
        let server = MCPServer()
        for await input in Self.stdinLines() {
            let response: String?
            switch input {
            case .line(let line): response = await server.handle(line)
            case .tooLarge: response = MCPServer.tooLargeResponse()
            }
            guard let response else { continue }
            // Written unbuffered: piped stdout would otherwise hold answers back.
            FileHandle.standardOutput.write(Data((response + "\n").utf8))
        }
    }

    /// stdin as lines, none longer than `MCPServer.maxLineBytes`. A blocking read runs on a dedicated thread instead
    /// of the cooperative pool, which the tool handlers still need.
    private static func stdinLines() -> AsyncStream<MCPLineReader.Item> {
        AsyncStream { continuation in
            Thread.detachNewThread {
                var reader = MCPLineReader()
                // A raw `read` returns what has arrived. `FileHandle.read(upToCount:)` waits to fill its buffer on a
                // pipe, holding every reply back while the client keeps stdin open.
                var chunk = [UInt8](repeating: 0, count: 64 * 1024)
                while true {
                    let count = chunk.withUnsafeMutableBytes { read(STDIN_FILENO, $0.baseAddress, $0.count) }
                    if count < 0, errno == EINTR { continue }
                    // A read error ends the input like end of file: the client is gone.
                    guard count > 0 else { break }
                    for item in reader.feed(Data(chunk[0..<count])) { continuation.yield(item) }
                }
                for item in reader.finish() { continuation.yield(item) }
                continuation.finish()
            }
        }
    }
}

/// Splits stdin bytes into request lines without ever holding more than `limit` bytes of one: a longer line is
/// dropped (answered once with `.tooLarge`) up to its newline, so a client cannot exhaust memory with a line that
/// never ends.
struct MCPLineReader {
    enum Item: Equatable {
        case line(String)
        case tooLarge
    }

    var limit = MCPServer.maxLineBytes
    private var buffer = Data()
    private var discarding = false

    init(limit: Int = MCPServer.maxLineBytes) { self.limit = limit }

    mutating func feed(_ chunk: Data) -> [Item] {
        var items: [Item] = []
        for byte in chunk {
            if byte == UInt8(ascii: "\n") {
                if discarding {
                    discarding = false
                } else {
                    items.append(.line(String(decoding: buffer, as: UTF8.self)))
                }
                buffer.removeAll(keepingCapacity: true)
            } else if !discarding {
                buffer.append(byte)
                if buffer.count > limit {
                    discarding = true
                    buffer = Data()
                    items.append(.tooLarge)
                }
            }
        }
        return items
    }

    /// The last line when the input ended without a newline.
    mutating func finish() -> [Item] {
        defer { buffer = Data() }
        guard !discarding, !buffer.isEmpty else { return [] }
        return [.line(String(decoding: buffer, as: UTF8.self))]
    }
}
