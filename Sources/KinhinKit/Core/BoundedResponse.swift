import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A response body that outgrew the cap its caller set. Not transient: a server that sends too much will do it again, so
/// retry loops treat it like any other non-`URLError` failure and stop.
struct ResponseTooLarge: LocalizedError, CategorizedError, Equatable, Sendable {
    let limit: Int

    var category: ErrorCategory { .runtime }

    var errorDescription: String? {
        "the response is larger than the \(Self.describe(limit)) kinhin accepts"
    }

    private static func describe(_ bytes: Int) -> String {
        bytes >= 1_048_576 ? "\(bytes / 1_048_576) MB" : bytes >= 1024 ? "\(bytes / 1024) KB" : "\(bytes) bytes"
    }
}

extension URLSession {
    /// `data(for:)` with a ceiling on the body. A `Content-Length` over `maxBytes` is refused before any body arrives,
    /// and a body with no (or a lying) length is cut off, and its transfer cancelled, the moment it passes `maxBytes`,
    /// so a hostile or broken server cannot make kinhin buffer an endless stream. The caps are chosen per call site:
    /// generous for a legitimate response, small enough that memory stays bounded.
    func boundedData(for request: URLRequest, maxBytes: Int) async throws -> (Data, URLResponse) {
        #if canImport(FoundationNetworking)
            // FoundationNetworking has no streaming `bytes(for:)`: the cap applies after the read there.
            let (data, response) = try await self.data(for: request)
            guard data.count <= maxBytes else { throw ResponseTooLarge(limit: maxBytes) }
            return (data, response)
        #else
            // `bytes(for:)` (not a per-task data delegate, which `data(for:delegate:)` never feeds) so the transfer
            // can be cancelled mid-stream; the session's own delegate (the redirect guard) still applies.
            let (stream, response) = try await bytes(for: request)
            let declared = response.expectedContentLength
            if declared > Int64(maxBytes) {
                stream.task.cancel()
                throw ResponseTooLarge(limit: maxBytes)
            }
            var buffer = [UInt8]()
            if declared > 0 { buffer.reserveCapacity(Int(declared)) }
            for try await byte in stream {
                if buffer.count >= maxBytes {
                    stream.task.cancel()
                    throw ResponseTooLarge(limit: maxBytes)
                }
                buffer.append(byte)
            }
            return (Data(buffer), response)
        #endif
    }
}
