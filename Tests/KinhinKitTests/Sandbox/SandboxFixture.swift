import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

extension SandboxHost {
    /// A Mac's host, whatever this test runs on.
    static func mac(
        home: String = "/Users/me", darwinTemp: String = "/var/f/T", darwinCache: String = "/var/f/C",
        supportDirectory: String = "/Users/me/support", detached: Bool = false
    ) -> SandboxHost {
        var host = SandboxHost(
            home: home, darwinTemp: darwinTemp, darwinCache: darwinCache, supportDirectory: supportDirectory,
            detached: detached)
        host.isMacOS = true
        return host
    }
}

/// A scratch directory holding a fake `srt` package, and the probe that finds it.
struct SandboxFixture {
    let root: URL
    let shell = FakeShell()

    init(srtVersion: String? = SandboxRequirements.srtVersion, node: String = "v24.1.0\n") throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-sandbox-\(UUID().uuidString)", isDirectory: true)
        let package = root.appendingPathComponent("pkg/dist", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: package.appendingPathComponent("cli.js"))
        if let srtVersion {
            try Data(#"{"version":"\#(srtVersion)"}"#.utf8)
                .write(to: root.appendingPathComponent("pkg/package.json"))
        }
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "--version", ShellResult(exitCode: 0, stdout: node, stderr: ""))
        ]
    }

    var srt: String { root.appendingPathComponent("pkg/dist/cli.js").path }

    /// A Mac with everything installed.
    func requirements(missing: Set<String> = []) -> SandboxRequirements {
        let paths = ["node": "/opt/node/bin/node", "rg": "/opt/rg/bin/rg", "srt": srt, "sandbox-exec": "/usr/bin/x"]
        var requirements = SandboxRequirements(shell: shell, locate: { missing.contains($0) ? nil : paths[$0] })
        requirements.isMacOS = true
        return requirements
    }

    /// A Linux host with everything installed, `srt`'s seccomp helper included.
    func linuxRequirements(
        missing: Set<String> = [], seccomp: Bool = true, userID: uid_t = 1000
    ) throws -> SandboxRequirements {
        for arch in ["arm64", "x64"] where seccomp {
            let folder = root.appendingPathComponent("pkg/vendor/seccomp/\(arch)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let helper = folder.appendingPathComponent("apply-seccomp")
            try Data("#!/bin/sh\n".utf8).write(to: helper)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        }
        let paths = [
            "node": "/opt/node/bin/node", "rg": "/usr/bin/rg", "srt": srt, "bwrap": "/usr/bin/bwrap",
            "socat": "/usr/bin/socat",
        ]
        var requirements = SandboxRequirements(shell: shell, locate: { missing.contains($0) ? nil : paths[$0] })
        requirements.isMacOS = false
        requirements.userID = userID
        return requirements
    }

    func launcher(
        missing: Set<String> = [], environment: [String: String] = [:]
    ) -> SrtLauncher {
        SrtLauncher(
            requirements: requirements(missing: missing), host: .mac(), callerEnvironment: environment)
    }

    /// Makes the fake `srt` run the command it is given, without any sandbox, and write down its arguments, its own
    /// environment and the one the supervisor starts with (`srt.args`, `srt.env`, `supervisor.env` in `root`).
    func runCommandsInFakeSrt() throws {
        let folder = SrtLauncher.quoted(root.path)
        let script = """
            #!/bin/sh
            cd \(folder) || exit 1
            /usr/bin/env > srt.env
            printf '%s\n' "$@" > srt.args
            before=${4%%exec /bin/sh*}
            exec /bin/sh -c "$before /usr/bin/env > \(folder)/supervisor.env; exec /bin/sh${4#*exec /bin/sh}"

            """
        try Data(script.utf8).write(to: URL(fileURLWithPath: srt))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: srt)
    }

    var directory: SandboxTaskDirectory {
        SandboxTaskDirectory(root: root.appendingPathComponent("run", isDirectory: true))
    }

    func remove() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(at: root)
    }
}
