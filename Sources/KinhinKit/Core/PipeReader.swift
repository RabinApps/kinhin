import Foundation
import Synchronization

#if !canImport(Darwin)
    import Glibc
#endif

/// Starts reading a child's pipe; see `PipeReader`.
@discardableResult
func readPipe(
    _ handle: FileHandle, onChunk: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void
) -> PipeReader {
    PipeReader(handle, onChunk: onChunk, onEnd: onEnd)
}

/// Hands every chunk of a child's pipe to `onChunk`, then calls `onEnd` exactly once: at end-of-file, or when the
/// reader is abandoned. No `onChunk` runs after `onEnd`.
///
/// Linux reads on its own thread: swift-corelibs `readabilityHandler` can miss end-of-file when the last bytes and
/// the hang-up arrive together, which left the caller waiting forever.
final class PipeReader: Sendable {
    /// Held around every read and callback, so abandoning waits for one in flight and nothing reads a closed
    /// descriptor, whose number may by then belong to another file.
    private let ended = Mutex(false)
    private let handle: FileHandle
    private let onEnd: @Sendable () -> Void

    init(
        _ handle: FileHandle, onChunk: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void
    ) {
        self.handle = handle
        self.onEnd = onEnd
        #if canImport(Darwin)
            handle.readabilityHandler = { [self] handle in
                ended.withLock { ended in
                    guard !ended else { return }
                    let chunk = handle.availableData
                    if chunk.isEmpty {
                        ended = true
                        handle.readabilityHandler = nil
                        onEnd()
                    } else {
                        onChunk(chunk)
                    }
                }
            }
        #else
            Thread.detachNewThread { [self] in
                var buffer = [UInt8](repeating: 0, count: 64 * 1024)
                var open = true
                while open {
                    // Waits in slices, so an abandoned reader notices.
                    var ready = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
                    let events = poll(&ready, 1, 100)
                    open = ended.withLock { ended in
                        guard !ended else { return false }
                        if events == 0 || (events < 0 && errno == EINTR) { return true }
                        let count = buffer.withUnsafeMutableBytes {
                            systemRead(handle.fileDescriptor, $0.baseAddress, $0.count)
                        }
                        if count < 0, errno == EINTR { return true }
                        if count <= 0 { return false }
                        onChunk(Data(buffer[0..<count]))
                        return true
                    }
                }
                // Closed here: on Linux, releasing the handle does not close it, so every run would leak its pipes.
                // A close that fails leaves nothing to recover: the output has been read.
                try? handle.close()
                let first = ended.withLock { ended in
                    defer { ended = true }
                    return !ended
                }
                if first { onEnd() }
            }
        #endif
    }

    /// Stops reading before end-of-file, for a pipe held open by a process nothing can wait for.
    func abandon() {
        let first = ended.withLock { ended in
            defer { ended = true }
            return !ended
        }
        guard first else { return }
        #if canImport(Darwin)
            handle.readabilityHandler = nil
            // Nothing is left to recover from a pipe that is being given up on.
            try? handle.close()
        #endif
        onEnd()
    }
}
