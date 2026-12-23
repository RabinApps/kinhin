import CKinhinSandbox
import Foundation

/// What Atlassian's runner may do on a Linux host besides what bubblewrap shows it (`OutsideRunnerBubblewrap`):
/// Landlock rules that `kinhin __outside-runner-exec` applies to itself before it becomes the runner's shell.
///
/// Bubblewrap mounts only what the runner needs, but it can still run and read all of that, and nothing it writes may
/// be run. So it may run only the allowed commands, the JDK, the shims and the loader they need; write only beneath
/// `write`; and read only beneath the paths named here. Not `/proc`: a guest could leave a link in a shared folder to
/// `/proc/self/mem` or `/proc/self/environ` and have the runner upload its own memory, secret and all. The JVM starts
/// without it. Each rule also grants reading, and ABI 4 and later limits TCP to `ports`.
struct OutsideRunnerLandlock: Equatable, Sendable {
    var execute: [String] = []
    var write: [String] = []
    var read: [String] = []
    var ports: [UInt16] = []

    struct Unavailable: LocalizedError, Equatable {
        let reason: String
        var errorDescription: String? { "Landlock cannot confine Atlassian's runner: \(reason)" }
    }

    /// The kernel's Landlock ABI, or nil when it has none.
    static var abi: Int32? {
        let version = kinhin_landlock_abi()
        return version >= 1 ? version : nil
    }

    /// The options of `__outside-runner-exec`, each path after its own flag, so none can be taken for the command.
    var arguments: [String] {
        execute.flatMap { ["--exec", $0] } + write.flatMap { ["--write", $0] } + read.flatMap { ["--read", $0] }
            + ports.flatMap { ["--tcp", String($0)] }
    }

    /// The rules and the command after `--`: an absolute path and its arguments.
    static func parse(_ arguments: [String]) throws -> (rules: OutsideRunnerLandlock, command: [String]) {
        var rules = OutsideRunnerLandlock()
        var rest = arguments[...]
        var separated = false
        while let flag = rest.popFirst() {
            if flag == "--" {
                separated = true
                break
            }
            guard let value = rest.popFirst() else { throw refused("\(flag) without a value") }
            switch flag {
            case "--exec": rules.execute.append(try path(value))
            case "--write": rules.write.append(try path(value))
            case "--read": rules.read.append(try path(value))
            case "--tcp":
                guard let port = UInt16(value), port > 0 else { throw refused("the port \(value)") }
                rules.ports.append(port)
            default: throw refused("the option \(flag)")
            }
        }
        guard separated, let program = rest.first, program.hasPrefix("/") else {
            throw refused("a command that is not an absolute path after --")
        }
        guard !rest.contains(where: { $0.utf8.contains(0) }) else { throw refused("a NUL in the command") }
        return (rules, Array(rest))
    }

    private static func path(_ value: String) throws -> String {
        guard value.hasPrefix("/"), !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else {
            throw refused("a path that is not absolute or has a control character")
        }
        return value
    }

    private static func refused(_ what: String) -> OutsideRunnerRequest.Refused {
        OutsideRunnerRequest.Refused(what: "\(what) for \(OutsideRunnerExecCommand.command)")
    }

    /// Restricts this process and all it starts. Throws, and restricts nothing, when the kernel has no Landlock or a
    /// rule cannot be made: the runner must not start unconfined.
    func enforce() throws {
        guard let abi = Self.abi else { throw Unavailable(reason: "this kernel has no Landlock, or has it turned off") }
        let ruleset = kinhin_landlock_ruleset(abi)
        guard ruleset >= 0 else { throw Unavailable(reason: "no ruleset (\(Self.describe(ruleset)))") }
        var enforced = false
        defer { if !enforced { _ = systemClose(ruleset) } }
        let rules: [(kinhin_landlock_kind, [String])] = [
            (KINHIN_LANDLOCK_READ, read), (KINHIN_LANDLOCK_EXECUTE, execute), (KINHIN_LANDLOCK_WRITE, write),
        ]
        for (kind, paths) in rules {
            for path in paths {
                let result = kinhin_landlock_allow_path(ruleset, abi, path, kind)
                guard result == 0 else { throw Unavailable(reason: "\(path): \(Self.describe(result))") }
            }
        }
        // Below ABI 4 Landlock cannot limit TCP; the network namespace already holds only loopback.
        if abi >= 4 {
            for port in ports {
                let result = kinhin_landlock_allow_port(ruleset, abi, port)
                guard result == 0 else { throw Unavailable(reason: "port \(port): \(Self.describe(result))") }
            }
        }
        enforced = true
        let result = kinhin_landlock_enforce(ruleset)
        guard result == 0 else { throw Unavailable(reason: Self.describe(result)) }
    }

    private static func describe(_ negativeErrno: Int32) -> String {
        String(cString: strerror(-negativeErrno))
    }

    /// The program interpreter an ELF file names (`PT_INTERP`), such as `/lib64/ld-linux-x86-64.so.2`. The kernel
    /// opens it for execution too, so Landlock must let it be run. Nil for anything else, a script included.
    static func interpreter(of path: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }  // Read only; nothing is lost when closing fails.
        func read(_ offset: UInt64, _ count: Int) -> [UInt8]? {
            // A file that cannot be read this far is no program with a loader.
            guard (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.read(upToCount: count),
                data.count == count
            else { return nil }
            return [UInt8](data)
        }
        // A 64-bit little-endian ELF header: what x86_64 and arm64 Linux run.
        guard let header = read(0, 64), header[0..<4] == [0x7F, 0x45, 0x4C, 0x46], header[4] == 2, header[5] == 1
        else { return nil }
        func number(_ bytes: [UInt8], _ at: Int, _ size: Int) -> UInt64 {
            (0..<size).reduce(UInt64(0)) { $0 | UInt64(bytes[at + $1]) << (8 * UInt64($1)) }
        }
        let (table, entrySize, entries) = (number(header, 32, 8), number(header, 54, 2), number(header, 56, 2))
        guard entrySize >= 56, entries < 256 else { return nil }
        for index in 0..<entries {
            guard let entry = read(table + index * entrySize, 56) else { return nil }
            guard number(entry, 0, 4) == 3 else { continue }
            let (offset, size) = (number(entry, 8, 8), number(entry, 32, 8))
            guard size > 1, size <= 4096, let name = read(offset, Int(size)) else { return nil }
            let path = String(decoding: name.prefix { $0 != 0 }, as: UTF8.self)
            return path.hasPrefix("/") ? path : nil
        }
        return nil
    }
}
