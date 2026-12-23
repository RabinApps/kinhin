import Foundation

/// What runs the Docker containers: the versions `docker version` reports for the daemon, and the known container
/// escapes those versions still have. A version that is missing or that kinhin cannot read is never a warning.
public struct DockerVersions: Codable, Equatable, Sendable {
    /// Docker Desktop's version (`4.101.0`); nil with another provider, or when it could not be read.
    public let desktop: String?
    /// The daemon's runc version as reported (`1.3.3`, `1.3.3-0ubuntu1~24.04.3`); nil when it names none.
    public let runc: String?

    public init(desktop: String?, runc: String?) {
        self.desktop = desktop
        self.runc = runc
    }

    /// The doctor's row: "Docker Desktop 4.101.0, runc 1.5.3".
    var summaryLine: String {
        [desktop.map { "Docker Desktop \($0)" }, "runc \(runc ?? "version unknown")"]
            .compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: - Known escapes

    /// Docker Desktop releases that fixed a way out of a container
    /// (https://docs.docker.com/security/security-announcements/), oldest first.
    private static let desktopFixes: [(version: String, problem: String)] = [
        ("4.44.3", "CVE-2025-9074: a container can control the Docker Engine and reach files on the host"),
        (
            "4.71.0",
            "CVE-2026-5817 and CVE-2026-5843: a container can run code on the host through Docker Model Runner"
        ),
    ]

    /// One warning per component with a publicly fixed escape; empty when there is none, or nothing is known.
    var warnings: [String] {
        var warnings: [String] = []
        if let desktop, let version = Version(desktop) {
            let open = Self.desktopFixes.filter { fix in Version(fix.version).map { version < $0 } ?? false }
            if let newest = open.last {
                warnings.append(
                    "Docker Desktop \(desktop) has known container escapes (\(open.map(\.problem).joined(separator: "; "))): "
                        + "update it to \(newest.version) or later (docs/isolation.md#runtime-versions)")
            }
        }
        if let runc, let version = Version(runc), Self.runcHasKnownEscape(version) {
            var warning =
                "runc \(runc) has known container escapes (CVE-2025-31133, CVE-2025-52565, CVE-2025-52881), fixed in "
                + "1.2.8, 1.3.3 and 1.4.0: "
            warning +=
                desktop == nil ? "update Docker Engine, or the app that provides it" : "update Docker Desktop"
            if version.hasSuffix {
                warning += ". Your distribution may have fixed this version itself: check its security notices"
            }
            warnings.append(warning + " (docs/isolation.md#runtime-versions)")
        }
        return warnings
    }

    /// The November 2025 escapes (GHSA-9493-h29p-rfm2, GHSA-qw9x-cqr3-wc7r, GHSA-cgrx-mc8f-2prm). Each release line
    /// got its own fix, and lines before 1.2 got none. The later GHSA-g2c3-j8g3-7gpw is left out: it needs a container
    /// to be checkpointed and restored, which kinhin never does.
    private static func runcHasKnownEscape(_ version: Version) -> Bool {
        let fixes = ["1.2.8", "1.3.3", "1.4.0-rc.3"].compactMap(Version.init)
        if let sameLine = fixes.first(where: { $0.line == version.line }) { return version < sameLine }
        return fixes.first.map { version < $0 } ?? false
    }

    /// `X.Y.Z`, with an optional leading `v`, `-rc.N` and distribution suffix.
    private struct Version: Comparable {
        let line: [Int]
        let patch: Int
        /// The release candidate's number; a final release sorts after all of them.
        let candidate: Int
        /// Whether anything else follows, as in a distribution's package version.
        let hasSuffix: Bool

        init?(_ text: String) {
            guard let match = text.wholeMatch(of: /v?(\d+)\.(\d+)\.(\d+)(?:-rc\.?(\d+))?(\D.*)?/),
                let major = Int(match.1), let minor = Int(match.2), let patch = Int(match.3)
            else { return nil }
            line = [major, minor]
            self.patch = patch
            candidate = match.4.flatMap { Int($0) } ?? .max
            hasSuffix = match.5 != nil
        }

        static func < (lhs: Version, rhs: Version) -> Bool {
            (lhs.line + [lhs.patch, lhs.candidate]).lexicographicallyPrecedes(rhs.line + [rhs.patch, rhs.candidate])
        }
    }
}

// MARK: - Probe

extension DockerVersions {
    /// Asks the daemon; nil when it cannot be asked or the answer cannot be read.
    static func probe(shell: ShellRunning = Shell(), binary: String = DockerRuntime.resolvedBinaryPath) async
        -> DockerVersions?
    {
        do {
            let result = try await shell.run(
                [binary, "version", "--format", "{{json .Server}}"], cwd: nil, timeout: 20)
            return result.succeeded ? parse(serverJSON: result.stdout) : nil
        } catch {
            Log.warn("docker", "could not read the daemon's versions: \(error.localizedDescription)")
            return nil
        }
    }

    /// `docker version --format '{{json .Server}}'`; nil when it is not the expected JSON.
    static func parse(serverJSON: String) -> DockerVersions? {
        struct Server: Decodable {
            struct Platform: Decodable { let Name: String? }
            struct Component: Decodable {
                let Name: String?
                let Version: String?
            }
            let Platform: Platform?
            let Components: [Component]?
        }
        // Output in another shape says nothing about the versions, so there is nothing to report.
        guard let server = try? JSONDecoder().decode(Server?.self, from: Data(serverJSON.utf8)) else { return nil }
        // "Docker Desktop 4.101.0 (247714)"
        let desktop = server.Platform?.Name?.firstMatch(of: /Docker Desktop v?(\d[^\s]*)/).map { String($0.1) }
        let runc = server.Components?.first { $0.Name == "runc" }?.Version
        return DockerVersions(desktop: desktop, runc: runc.flatMap { $0.isEmpty ? nil : $0 })
    }
}
