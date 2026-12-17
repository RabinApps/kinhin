import Foundation

/// The Linux kernel Apple's `container` boots its VMs with. It is installed once (`AppleContainerRuntime.ensureKernel`)
/// and upgrading `container` does not replace it, so it misses later kernel fixes until someone updates it.
public struct AppleContainerKernel: Codable, Equatable, Sendable {
    /// The default kernel's file name, such as `vmlinux-6.18.56-208-debug`.
    public let name: String
    /// Whole days since it was installed; nil when the date could not be read.
    public let ageDays: Int?
    /// The kernel the installed `container` recommends; nil when it could not be asked.
    public let recommended: String?

    public init(name: String, ageDays: Int?, recommended: String?) {
        self.name = name
        self.ageDays = ageDays
        self.recommended = recommended
    }

    /// Installs the kernel the installed `container` recommends, also over one with the same name.
    public static let updateCommand = "container system kernel set --recommended --force"

    /// The doctor's row: the kernel, its age and, unless `warning` says it, how to update it.
    var summaryLine: String {
        let age = ageDays.map { $0 == 0 ? "installed today" : "installed \($0) day\($0 == 1 ? "" : "s") ago" }
        let line = "\(name), \(age ?? "install date unknown")"
        // The warning already says how to update.
        if warning != nil { return line + " ⚠" }
        return line + (recommended == name ? " ✓ (the one container recommends)" : "")
            + " — to update: upgrade container, then run: \(Self.updateCommand)"
    }

    /// Set when `container` recommends another kernel, as it does after an upgrade.
    var warning: String? {
        guard let recommended, recommended != name else { return nil }
        let age = ageDays.map { ", installed \($0) day\($0 == 1 ? "" : "s") ago," } ?? ""
        return "Apple containers boot the Linux kernel \(name)\(age) but the installed container recommends "
            + "\(recommended): upgrading container does not replace the kernel. Update it with: \(Self.updateCommand) "
            + "(docs/isolation.md#runtime-versions)"
    }
}

// MARK: - Probe

extension AppleContainerKernel {
    /// Reads the default kernel from `directory` and asks `container` which one it recommends. nil when there is no
    /// default kernel kinhin can name.
    static func probe(
        shell: ShellRunning = Shell(), binary: String = AppleContainerRuntime.resolvedBinaryPath,
        directory: URL = AppleContainerRuntime.kernelDirectory, now: Date = Date()
    ) async -> AppleContainerKernel? {
        let link = directory.appendingPathComponent("default.kernel-arm64").path
        // `container` keeps its default as a link; without one there is nothing to report.
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: link) else { return nil }
        // The link is made again at every install, so its own date is the install date (the kernel file can carry its
        // build date). An unreadable date is reported as unknown.
        let installed = (try? FileManager.default.attributesOfItem(atPath: link))?[.modificationDate] as? Date
        return AppleContainerKernel(
            name: URL(fileURLWithPath: target).lastPathComponent,
            ageDays: installed.map { max(0, Int(now.timeIntervalSince($0) / 86_400)) },
            recommended: await recommendedKernel(shell: shell, binary: binary))
    }

    private static func recommendedKernel(shell: ShellRunning, binary: String) async -> String? {
        do {
            let result = try await shell.run(
                [binary, "system", "property", "list", "--format", "json"], cwd: nil, timeout: 20)
            return result.succeeded ? recommendedKernel(propertiesJSON: result.stdout) : nil
        } catch {
            Log.warn("container", "could not read the recommended kernel: \(error.localizedDescription)")
            return nil
        }
    }

    /// The file name of `kernel.binaryPath` in `container system property list --format json`.
    static func recommendedKernel(propertiesJSON: String) -> String? {
        struct Properties: Decodable {
            struct Kernel: Decodable { let binaryPath: String? }
            let kernel: Kernel?
        }
        // An older CLI prints another shape: then the recommendation is unknown.
        let properties = try? JSONDecoder().decode(Properties.self, from: Data(propertiesJSON.utf8))
        guard let path = properties?.kernel?.binaryPath, !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path).lastPathComponent
    }
}
