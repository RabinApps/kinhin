#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The `SOCK_STREAM` argument to `socket(2)`. Glibc declares it as an enum, Darwin as an Int32.
#if os(Linux)
    let tcpSocketType = Int32(SOCK_STREAM.rawValue)
#else
    let tcpSocketType = SOCK_STREAM
#endif
