import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

// OutsideRunnerTunnel — the system's resolver and sockets, which the relay uses unless a test gives it others.
extension OutsideRunnerTunnel {
    static func systemResolve(_ host: String) throws -> [OutsideRunnerAddress] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = streamSocketType
        var list: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &list)
        guard status == 0 else {
            throw POSIXError(.EHOSTUNREACH)
        }
        defer { freeaddrinfo(list) }
        var addresses: [OutsideRunnerAddress] = []
        var entry = list
        while let current = entry?.pointee {
            if let raw = current.ai_addr {
                switch Int32(raw.pointee.sa_family) {
                case AF_INET:
                    raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                        addresses.append(.v4(UInt32(bigEndian: $0.pointee.sin_addr.s_addr)))
                    }
                case AF_INET6:
                    raw.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                        addresses.append(.v6(withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) }))
                    }
                default:
                    // A family it cannot judge counts as private.
                    addresses.append(.v4(0))
                }
            }
            entry = current.ai_next
        }
        return addresses
    }

    /// Connects within `connectSeconds`; nil when it cannot.
    static func systemDial(_ address: OutsideRunnerAddress, _ port: UInt16) -> Int32? {
        var storage = sockaddr_storage()
        let length: Int
        switch address {
        case .v4(let value):
            length = MemoryLayout<sockaddr_in>.size
            withUnsafeMutablePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                    #if canImport(Darwin)
                        pointer.pointee.sin_len = UInt8(length)
                    #endif
                    pointer.pointee.sin_family = sa_family_t(AF_INET)
                    pointer.pointee.sin_port = port.bigEndian
                    pointer.pointee.sin_addr.s_addr = value.bigEndian
                }
            }
        case .v6(let bytes):
            guard bytes.count == 16 else { return nil }
            length = MemoryLayout<sockaddr_in6>.size
            withUnsafeMutablePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { pointer in
                    #if canImport(Darwin)
                        pointer.pointee.sin6_len = UInt8(length)
                    #endif
                    pointer.pointee.sin6_family = sa_family_t(AF_INET6)
                    pointer.pointee.sin6_port = port.bigEndian
                    withUnsafeMutableBytes(of: &pointer.pointee.sin6_addr) { $0.copyBytes(from: bytes) }
                }
            }
        }
        let fd = socket(Int32(storage.ss_family), streamSocketType, 0)
        guard fd >= 0 else { return nil }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        // Linux has no such option: `init` ignores SIGPIPE in the whole process instead.
        #if canImport(Darwin)
            var on: Int32 = 1
            _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        #endif
        let flags = fcntl(fd, F_GETFL)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        let started = withUnsafePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(length)) }
        }
        var connected = started == 0
        if !connected, errno == EINPROGRESS {
            var ready = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            var problem: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            connected =
                poll(&ready, 1, connectSeconds * 1000) == 1
                && getsockopt(fd, SOL_SOCKET, SO_ERROR, &problem, &size) == 0 && problem == 0
        }
        guard connected else {
            _ = systemClose(fd)
            return nil
        }
        _ = fcntl(fd, F_SETFL, flags)
        return fd
    }
}
