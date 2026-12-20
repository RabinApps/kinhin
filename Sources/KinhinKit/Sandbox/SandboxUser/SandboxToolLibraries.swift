import Foundation

/// The libraries a Mac program loads that macOS does not bring. Homebrew's Node and ripgrep need some from Homebrew's
/// own folders, so a copy of the program alone would not start.
enum SandboxToolLibraries {
    private static let maxCommandBytes = 1 << 20
    private static let maxArchitectures = 16

    /// Empty for a file that is not a 64-bit Mach-O program, such as a script.
    static func foreign(in file: SandboxToolFiles.Handle) -> [String] {
        let start = SandboxToolFiles.bytes(of: file, at: 0, count: 8 + maxArchitectures * 20)
        var offsets = [0]
        // A universal file: big-endian, one 20-byte entry per architecture with its offset at byte 8.
        if word(start, at: 0)?.bigEndian == 0xcafe_babe {
            let count = min(Int(word(start, at: 4)?.bigEndian ?? 0), maxArchitectures)
            offsets = (0..<count).compactMap { word(start, at: 8 + $0 * 20 + 8).map { Int($0.bigEndian) } }
        }
        var found: [String] = []
        for library in offsets.flatMap({ libraries(in: file, at: $0) })
        where !library.hasPrefix("/usr/lib/") && !library.hasPrefix("/System/") && !found.contains(library) {
            found.append(library)
        }
        return found
    }

    private static func libraries(in file: SandboxToolFiles.Handle, at offset: Int) -> [String] {
        let header = SandboxToolFiles.bytes(of: file, at: offset, count: 32)
        guard word(header, at: 0)?.littleEndian == 0xfeed_facf, let size = word(header, at: 20)?.littleEndian else {
            return []
        }
        let commands = SandboxToolFiles.bytes(of: file, at: offset + 32, count: min(Int(size), maxCommandBytes))
        var names: [String] = []
        var position = 0
        while let kind = word(commands, at: position)?.littleEndian,
            let length = word(commands, at: position + 4).map({ Int($0.littleEndian) }), length >= 8
        {
            // LC_LOAD_DYLIB and LC_REEXPORT_DYLIB; a weak or lazy one may be missing.
            if kind == 0xc || kind == 0x8000_001f, let name = word(commands, at: position + 8)?.littleEndian,
                Int(name) < length, position + length <= commands.count
            {
                let text = commands[(position + Int(name))..<(position + length)].prefix { $0 != 0 }
                names.append(String(decoding: text, as: UTF8.self))
            }
            position += length
        }
        return names
    }

    private static func word(_ data: Data, at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        return data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }
}
