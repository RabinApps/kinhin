import Foundation

#if !canImport(Darwin)
    import Glibc
#endif

/// Hands every chunk of a child's pipe to `onChunk`, then calls `onEnd` exactly once at end-of-file.
///
/// Linux reads on its own thread: swift-corelibs `readabilityHandler` can miss end-of-file when the last bytes and
/// the hang-up arrive together, which left the caller waiting forever.
func readPipe(
    _ handle: FileHandle, onChunk: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void
) {
    #if canImport(Darwin)
        handle.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                onEnd()
            } else {
                onChunk(chunk)
            }
        }
    #else
        Thread.detachNewThread {
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            // `handle` is captured, so its descriptor stays open until the loop ends.
            while true {
                let count = buffer.withUnsafeMutableBytes {
                    systemRead(handle.fileDescriptor, $0.baseAddress, $0.count)
                }
                if count < 0, errno == EINTR { continue }
                if count <= 0 { break }
                onChunk(Data(buffer[0..<count]))
            }
            // Closed here: on Linux, releasing the handle does not close it, so every run would leak its pipes.
            // A close that fails leaves nothing to recover: the output has been read.
            try? handle.close()
            onEnd()
        }
    #endif
}
