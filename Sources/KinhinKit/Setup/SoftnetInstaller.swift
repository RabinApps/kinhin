import Foundation

/// Installs `softnet`, Tart's network helper that keeps a VM off the local network and away from other VMs
/// (`tart run --net-softnet`), for `kinhin setup repair softnet`. Tart runs it as root, so after the Homebrew install
/// the binary is made root-owned and setuid, as docs/runtimes.md describes; `sudo` asks for the password in the
/// terminal. Kinhin Relay jobs need it unless the machine allows the local network, and so does `tart_softnet: true`.
public struct SoftnetInstaller: Sendable {
    /// Runs one command; `interactive` ones (sudo) get the terminal so they can ask for a password.
    public typealias Runner = @Sendable (_ argv: [String], _ interactive: Bool) async throws -> Int32

    static let formula = "openai/tools/softnet"

    let brew: String?
    let find: @Sendable () -> String?
    let isSetuidRoot: @Sendable (String) -> Bool
    let runner: Runner

    public init(
        brew: String? = RuntimeInstaller.brewPath,
        find: @escaping @Sendable () -> String? = { Paths.findExecutable(named: "softnet") },
        isSetuidRoot: @escaping @Sendable (String) -> Bool = SoftnetInstaller.isSetuidRoot(_:),
        runner: @escaping Runner = SoftnetInstaller.run(_:interactive:)
    ) {
        self.brew = brew
        self.find = find
        self.isSetuidRoot = isSetuidRoot
        self.runner = runner
    }

    public enum Failure: LocalizedError, Equatable {
        case brewMissing
        case commandFailed(String)
        case notFoundAfterInstall

        public var errorDescription: String? {
            switch self {
            case .brewMissing:
                return "Homebrew isn't installed. Install it from https://brew.sh, then run this again."
            case .commandFailed(let command): return "`\(command)` failed."
            case .notFoundAfterInstall: return "softnet was installed but isn't on PATH. Open a new terminal and retry."
            }
        }
    }

    /// Installs softnet unless present, then gives it the root setuid bit unless it has it. `output` gets each step.
    public func install(output: (String) -> Void) async throws {
        var path = find()
        if path == nil {
            guard let brew else { throw Failure.brewMissing }
            output("installing softnet: brew install \(Self.formula)")
            try await step([brew, "install", Self.formula], interactive: false)
            path = find()
        }
        guard let path else { throw Failure.notFoundAfterInstall }
        let binary = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        if isSetuidRoot(binary) {
            output("softnet is installed and runs as root: \(binary)")
            return
        }
        output("Tart runs softnet as root. sudo may ask for your password to set that up:")
        try await step(["/usr/bin/sudo", "/usr/sbin/chown", "root", binary], interactive: true)
        try await step(["/usr/bin/sudo", "/bin/chmod", "u+s", binary], interactive: true)
        output("softnet is ready: \(binary). Repeat this after `brew upgrade softnet`.")
    }

    private func step(_ argv: [String], interactive: Bool) async throws {
        let status = try await runner(argv, interactive)
        guard status == 0 else { throw Failure.commandFailed(argv.joined(separator: " ")) }
    }

    /// Whether `path` is owned by root with the setuid bit.
    public static func isSetuidRoot(_ path: String) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),  // unreadable: not set up
            let owner = attributes[.ownerAccountID] as? NSNumber,
            let mode = attributes[.posixPermissions] as? NSNumber
        else { return false }
        return owner.intValue == 0 && mode.intValue & 0o4000 != 0
    }

    /// Runs `argv`, with the terminal attached when `interactive`.
    public static func run(_ argv: [String], interactive: Bool) async throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: argv[0])
        process.arguments = Array(argv.dropFirst())
        if !interactive {
            process.standardInput = FileHandle.nullDevice
        }
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}
