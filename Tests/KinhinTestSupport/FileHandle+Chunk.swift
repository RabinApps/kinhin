import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

extension FileHandle {
    /// What one `read` returns, empty on end-of-file or an error. For sockets: when a server closes with input still
    /// unread, Linux reports "connection reset", which `availableData` turns into a crash.
    public func availableChunk() -> Data {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        #if canImport(Darwin)
            let count = Darwin.read(fileDescriptor, &buffer, buffer.count)
        #else
            let count = Glibc.read(fileDescriptor, &buffer, buffer.count)
        #endif
        return count > 0 ? Data(buffer.prefix(count)) : Data()
    }
}
