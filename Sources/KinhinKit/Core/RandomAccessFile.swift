import Foundation

#if canImport(Darwin)
    import CryptoKit
#else
    import Crypto
#endif

/// A file that is read at any position, a piece at a time, so that one of many gigabytes never has to fit in memory.
final class RandomAccessFile: Sendable {
    let url: URL
    let size: Int64
    private let descriptor: Int32

    /// Opens a regular file; anything else, a symlink included, is refused.
    init(_ url: URL) throws {
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw Self.systemError() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            close(descriptor)
            throw POSIXError(.EINVAL)
        }
        self.url = url
        self.descriptor = descriptor
        size = Int64(info.st_size)
    }

    deinit { close(descriptor) }

    /// Exactly `count` bytes from `offset` on. A file that ends before that throws.
    func read(at offset: Int64, count: Int) throws -> Data {
        guard offset >= 0, count >= 0, Int64(count) <= size - offset else { throw CocoaError(.fileReadCorruptFile) }
        var data = Data(count: count)
        try data.withUnsafeMutableBytes { buffer in
            var done = 0
            while done < count {
                let got = pread(
                    descriptor, buffer.baseAddress.map { $0 + done }, count - done, off_t(offset) + off_t(done))
                if got < 0, errno == EINTR { continue }
                guard got >= 0 else { throw Self.systemError() }
                guard got > 0 else { throw CocoaError(.fileReadCorruptFile) }
                done += got
            }
        }
        return data
    }

    private static func systemError() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}

/// Part of a file.
struct FileRange: Sendable {
    let file: RandomAccessFile
    let offset: Int64
    let count: Int64

    init(_ file: RandomAccessFile, offset: Int64, count: Int64) {
        self.file = file
        self.offset = offset
        self.count = count
    }

    /// The whole of `file`.
    init(_ file: RandomAccessFile) { self.init(file, offset: 0, count: file.size) }

    /// Cuts it into pieces of `size` bytes, the last one shorter.
    func pieces(of size: Int) -> [FileRange] {
        stride(from: 0, to: count, by: Int64.Stride(size)).map {
            FileRange(file, offset: offset + $0, count: min(Int64(size), count - $0))
        }
    }

    /// All of it, in memory.
    func data() throws -> Data { try file.read(at: offset, count: Int(count)) }

    /// Its lowercase hex SHA-256.
    func sha256() throws -> String {
        var hasher = SHA256()
        for piece in pieces(of: 4 << 20) {
            try Task.checkCancellation()
            hasher.update(data: try piece.data())
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
