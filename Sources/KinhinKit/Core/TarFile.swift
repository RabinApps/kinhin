import Foundation

/// Reads the entries of an uncompressed tar archive one after the other: ustar, with the pax and GNU extensions that
/// image layers use for long names and large files. It never writes anything, so a hostile name can do no harm here.
struct TarReader {
    enum Kind: Sendable { case file, directory, link, other }

    struct Entry: Sendable {
        /// As the archive has it, without a leading `./` or `/`.
        let path: String
        let kind: Kind
        /// The contents of a file; empty for everything else.
        let contents: FileRange
    }

    struct Malformed: LocalizedError {
        let reason: String
        var errorDescription: String? { "it isn't a tar archive kinhin can read: \(reason)" }
    }

    private static let block = 512
    /// The most an extension header (a long name, pax records) may hold.
    private static let maxExtension: Int64 = 1 << 20

    private let archive: FileRange
    private var position: Int64 = 0

    init(_ archive: FileRange) { self.archive = archive }

    /// The next entry, nil at the end of the archive.
    mutating func next() throws -> Entry? {
        var longName: String?
        var pax: [String: String] = [:]
        while true {
            guard let header = try nextHeader() else {
                guard longName == nil, pax.isEmpty else { throw Malformed(reason: "it ends in the middle") }
                return nil
            }
            let type = header[156]
            // These have no contents, whatever their size says.
            let hasContents = !(UInt8(ascii: "1")...UInt8(ascii: "6")).contains(type)
            let stated = try pax["size"].map { text in
                guard let size = Int64(text), size >= 0 else { throw Malformed(reason: "a size isn't a number") }
                return size
            }
            let size = hasContents ? try stated ?? Self.number(header[124..<136]) : 0
            let start = position
            guard size <= archive.count - start else { throw Malformed(reason: "it ends in the middle") }
            let contents = FileRange(archive.file, offset: archive.offset + start, count: size)
            position = min(
                archive.count, start + (size + Int64(Self.block) - 1) / Int64(Self.block) * Int64(Self.block))

            switch type {
            case UInt8(ascii: "L"): longName = Self.text(try Self.extensionData(contents))
            case UInt8(ascii: "K"), UInt8(ascii: "g"): break  // a long link target; defaults no layer relies on
            case UInt8(ascii: "x"): pax = try Self.records(try Self.extensionData(contents))
            case UInt8(ascii: "S"): throw Malformed(reason: "it has sparse files")
            default:
                guard !pax.keys.contains(where: { $0.hasPrefix("GNU.sparse.") }) else {
                    throw Malformed(reason: "it has sparse files")
                }
                let name = pax["path"] ?? longName ?? Self.name(in: header)
                return Entry(path: Self.relative(name), kind: Self.kind(type, name: name), contents: contents)
            }
        }
    }

    private mutating func nextHeader() throws -> [UInt8]? {
        // Some writers leave out the two empty blocks that end an archive.
        guard position < archive.count else { return nil }
        guard archive.count - position >= Int64(Self.block) else { throw Malformed(reason: "it ends in the middle") }
        let header = [UInt8](try archive.file.read(at: archive.offset + position, count: Self.block))
        position += Int64(Self.block)
        if header.allSatisfy({ $0 == 0 }) { return nil }
        let sum = header.enumerated().reduce(0) { $0 + ((148..<156).contains($1.offset) ? 32 : Int64($1.element)) }
        guard try Self.number(header[148..<156]) == sum else { throw Malformed(reason: "a header is damaged") }
        return header
    }

    // MARK: - Fields

    private static func kind(_ type: UInt8, name: String) -> Kind {
        switch type {
        // Old archives mark a directory only by the slash.
        case 0, UInt8(ascii: "0"), UInt8(ascii: "7"): return name.hasSuffix("/") ? .directory : .file
        case UInt8(ascii: "1"), UInt8(ascii: "2"): return .link
        case UInt8(ascii: "5"): return .directory
        default: return .other
        }
    }

    private static func relative(_ path: String) -> String {
        path.split(separator: "/", omittingEmptySubsequences: true).filter { $0 != "." }.joined(separator: "/")
    }

    private static func name(in header: [UInt8]) -> String {
        let name = text(Data(header[0..<100]))
        // GNU's own format uses the prefix's place for something else.
        guard Array(header[257..<263]) == Array("ustar\0".utf8) else { return name }
        let prefix = text(Data(header[345..<500]))
        return prefix.isEmpty ? name : "\(prefix)/\(name)"
    }

    private static func text(_ data: Data) -> String { String(decoding: data.prefix { $0 != 0 }, as: UTF8.self) }

    /// Octal digits, or for a large number the bytes themselves after a marker bit.
    private static func number(_ field: ArraySlice<UInt8>) throws -> Int64 {
        guard let first = field.first else { return 0 }
        if first & 0x80 != 0 {
            var value: Int64 = Int64(first & 0x7F)
            for byte in field.dropFirst() {
                guard value < Int64.max >> 9 else { throw Malformed(reason: "a size is too large") }
                value = value << 8 | Int64(byte)
            }
            return value
        }
        let digits = field.filter { $0 != 0 && $0 != 32 }
        guard !digits.isEmpty else { return 0 }
        guard let value = Int64(String(decoding: digits, as: UTF8.self), radix: 8), value >= 0 else {
            throw Malformed(reason: "a number isn't octal")
        }
        return value
    }

    private static func extensionData(_ contents: FileRange) throws -> Data {
        guard contents.count <= maxExtension else { throw Malformed(reason: "a name is too long") }
        return try contents.data()
    }

    /// Pax records: `LENGTH KEY=VALUE\n`, where the length counts the whole record.
    private static func records(_ data: Data) throws -> [String: String] {
        var records: [String: String] = [:]
        var rest = data[...]
        while let space = rest.firstIndex(of: 32) {
            guard let length = Int(String(decoding: rest[..<space], as: UTF8.self)), length <= rest.count,
                length > space - rest.startIndex + 1
            else { throw Malformed(reason: "an extension header is damaged") }
            let record = rest[(space + 1)..<(rest.startIndex + length - 1)]
            if let equals = record.firstIndex(of: UInt8(ascii: "=")) {
                records[String(decoding: record[..<equals], as: UTF8.self)] =
                    String(decoding: record[(equals + 1)...], as: UTF8.self)
            }
            rest = rest[(rest.startIndex + length)...]
        }
        return records
    }
}

/// Writes a plain tar archive: short names, regular files and directories.
struct TarWriter {
    let url: URL
    private let handle: FileHandle
    private var unpadded: Int64 = 0

    /// Creates `url`, readable only by its owner. A file that is already there is refused.
    init(creating url: URL) throws {
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC | O_APPEND, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        self.url = url
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    mutating func directory(_ name: String) throws { try header("\(name)/", size: 0, mode: 0o755, type: "5") }

    mutating func file(_ name: String, _ data: Data) throws {
        try beginFile(name, size: Int64(data.count))
        try append(data)
        try endFile()
    }

    /// Starts a file whose `size` bytes follow through `append`, or are added to the archive by another process.
    mutating func beginFile(_ name: String, size: Int64) throws {
        try header(name, size: size, mode: 0o644, type: "0")
        unpadded = size
    }

    func append(_ data: Data) throws { try handle.write(contentsOf: data) }

    mutating func endFile() throws {
        let rest = Int(unpadded % 512)
        if rest > 0 { try handle.write(contentsOf: Data(count: 512 - rest)) }
        unpadded = 0
    }

    /// Where the next byte goes.
    func position() throws -> Int64 { Int64(try handle.seekToEnd()) }

    func finish() throws {
        try handle.write(contentsOf: Data(count: 1024))
        try handle.close()
    }

    private func header(_ name: String, size: Int64, mode: Int, type: Character) throws {
        precondition(name.utf8.count < 100, "kinhin only writes short names")
        var header = [UInt8](repeating: 0, count: 512)
        func put(_ text: String, at offset: Int) {
            for (index, byte) in text.utf8.enumerated() { header[offset + index] = byte }
        }
        func octal(_ value: Int64, digits: Int) -> String {
            let text = String(value, radix: 8)
            return String(repeating: "0", count: max(0, digits - text.count)) + text
        }
        put(name, at: 0)
        put(octal(Int64(mode), digits: 7), at: 100)
        put(octal(0, digits: 7), at: 108)
        put(octal(0, digits: 7), at: 116)
        if size < 1 << 33 {
            put(octal(size, digits: 11), at: 124)
        } else {
            // Over 8 GB there is no room for the digits: the bytes themselves, after a marker bit.
            header[124] = 0x80
            for index in 0..<8 { header[135 - index] = UInt8(truncatingIfNeeded: size >> (8 * index)) }
        }
        put(octal(0, digits: 11), at: 136)
        put(String(type), at: 156)
        put("ustar", at: 257)
        put("00", at: 263)
        put("        ", at: 148)
        put(octal(header.reduce(0) { $0 + Int64($1) }, digits: 6) + "\0 ", at: 148)
        try handle.write(contentsOf: Data(header))
    }
}
