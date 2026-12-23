import Foundation
import Synchronization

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
            let (data, response) = try await cancellableData(for: request)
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

#if canImport(FoundationNetworking)
    extension URLSession {
        /// `data(for:)` without its deadlock on Linux. There, cancelling the caller's task cancels the transfer while
        /// Swift still holds that task's lock, and the cancel waits for the session's queue; if that queue is just then
        /// finishing the same request, it waits for the lock to resume the caller, and both wait for good. Here the
        /// cancel is sent from another queue, once the lock is released, and the answer comes through a completion
        /// handler. The session's delegate, the redirect guard, still applies.
        fileprivate func cancellableData(for request: URLRequest) async throws -> (Data, URLResponse) {
            let transfer = Transfer()
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let task = dataTask(with: request) { data, response, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else if let response {
                            continuation.resume(returning: (data ?? Data(), response))
                        } else {
                            continuation.resume(throwing: URLError(.badServerResponse))
                        }
                    }
                    transfer.start(task)
                }
            } onCancel: {
                transfer.cancel()
            }
        }
    }

    /// One transfer and whether its caller was cancelled, which can happen before the transfer exists.
    private final class Transfer: Sendable {
        private let state = Mutex<(task: URLSessionDataTask?, cancelled: Bool)>((nil, false))

        func start(_ task: URLSessionDataTask) {
            let cancelled = state.withLock { state in
                state.task = task
                return state.cancelled
            }
            // Started even when cancelled already: a cancelled task still calls its completion handler, which ends
            // the wait, and one never started would not.
            task.resume()
            if cancelled { Self.cancel(task) }
        }

        func cancel() {
            let task = state.withLock { state in
                state.cancelled = true
                return state.task
            }
            if let task { Self.cancel(task) }
        }

        private static func cancel(_ task: URLSessionDataTask) {
            // Not as a lock: `cancel()` blocks on the session's queue, so it runs on a plain thread, off Swift's own.
            DispatchQueue.global().async { task.cancel() }  // rules-lint: allow legacy-sync
        }
    }
#endif
