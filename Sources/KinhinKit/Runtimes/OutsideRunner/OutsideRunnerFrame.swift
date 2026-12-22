import Foundation

/// One message between a shim and the helper: a kind, a length and that many bytes. A shim sends one `.request` and
/// gets output frames, then one `.exit`.
struct OutsideRunnerFrame: Equatable, Sendable {
    enum Stream: UInt8, Sendable { case stdout = 1, stderr = 2 }
    enum Kind: UInt8, Sendable { case stdout = 1, stderr = 2, exit = 3, request = 4 }

    struct Request: Codable, Equatable, Sendable {
        let tool: String
        let arguments: [String]
    }

    static let maximumPayload = 1 << 20

    let kind: Kind
    let payload: Data

    static func output(_ data: Data, to stream: Stream) -> [OutsideRunnerFrame] {
        let kind: Kind = stream == .stdout ? .stdout : .stderr
        return stride(from: 0, to: data.count, by: maximumPayload).map { offset in
            OutsideRunnerFrame(kind: kind, payload: Data(data.dropFirst(offset).prefix(maximumPayload)))
        }
    }

    static func exit(_ status: Int32) -> OutsideRunnerFrame {
        OutsideRunnerFrame(kind: .exit, payload: Data([UInt8(truncatingIfNeeded: status)]))
    }

    /// Blocks until all of it is sent; false when the other side is gone.
    func send(to fd: Int32) -> Bool {
        let length = UInt32(payload.count)
        var bytes = Data([kind.rawValue])
        for shift in [24, 16, 8, 0] { bytes.append(UInt8(truncatingIfNeeded: length >> UInt32(shift))) }
        bytes.append(payload)
        return Self.writeAll(bytes, to: fd)
    }

    static func writeAll(_ data: Data, to fd: Int32) -> Bool {
        data.withUnsafeBytes { buffer in
            var sent = 0
            while sent < buffer.count {
                let count = write(fd, buffer.baseAddress.map { $0 + sent }, buffer.count - sent)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                sent += count
            }
            return true
        }
    }

    /// Blocks for one whole message; nil at the end of the stream and for anything malformed.
    static func receive(from fd: Int32) -> OutsideRunnerFrame? {
        guard let header = readExactly(5, from: fd), let kind = Kind(rawValue: header[0]) else { return nil }
        let length = header.dropFirst().reduce(0) { $0 << 8 | Int($1) }
        guard length <= maximumPayload, let payload = readExactly(length, from: fd) else { return nil }
        return OutsideRunnerFrame(kind: kind, payload: payload)
    }

    private static func readExactly(_ count: Int, from fd: Int32) -> Data? {
        var bytes = [UInt8](repeating: 0, count: count)
        var got = 0
        while got < count {
            let more = bytes.withUnsafeMutableBytes { systemRead(fd, $0.baseAddress.map { $0 + got }, count - got) }
            if more < 0, errno == EINTR { continue }
            guard more > 0 else { return nil }
            got += more
        }
        return Data(bytes)
    }

    /// A unix socket and the address of `path`, for `bind` or `connect`.
    static func withAddress(
        _ path: String, _ body: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let fd = socket(AF_UNIX, streamSocketType, 0)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else {
            let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            _ = systemClose(fd)
            throw code
        }
        return fd
    }
}
