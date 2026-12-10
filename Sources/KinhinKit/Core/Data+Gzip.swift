import Foundation

#if !canImport(Darwin)
    import CZlib
#endif

// MARK: - gzip

extension Data {
    /// This data as a gzip member (RFC 1952), decodable with `gzip -dc` on
    /// macOS and Debian/Ubuntu guests. Foundation's `.zlib` algorithm emits
    /// raw DEFLATE (RFC 1951); this adds the gzip header and CRC32/size trailer.
    func gzipped() throws -> Data {
        let deflated = try rawDeflated()
        var out = Data([0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03])
        out.append(deflated)
        Swift.withUnsafeBytes(of: Self.crc32(self).littleEndian) { out.append(contentsOf: $0) }
        Swift.withUnsafeBytes(of: UInt32(truncatingIfNeeded: count).littleEndian) { out.append(contentsOf: $0) }
        return out
    }

    #if canImport(Darwin)
        private func rawDeflated() throws -> Data {
            try (self as NSData).compressed(using: .zlib) as Data
        }
    #else
        /// `compress2` writes a zlib stream (RFC 1950); dropping its 2-byte header and 4-byte checksum
        /// leaves the raw DEFLATE data.
        private func rawDeflated() throws -> Data {
            var length = compressBound(uLong(count))
            var out = [UInt8](repeating: 0, count: Int(length))
            let status = withUnsafeBytes { input in
                compress2(&out, &length, input.bindMemory(to: UInt8.self).baseAddress, uLong(count), Z_BEST_COMPRESSION)
            }
            guard status == Z_OK, length > 6 else { throw CocoaError(.coderInvalidValue) }
            return Data(out[2..<Int(length) - 4])
        }
    #endif

    /// CRC-32 (IEEE 802.3, reflected polynomial 0xEDB88320) as gzip requires.
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
            }
        }
        return ~crc
    }
}
