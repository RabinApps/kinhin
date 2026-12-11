import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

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

    func requirements(missing: Set<String> = []) -> SandboxRequirements {
        let paths = ["node": "/opt/node/bin/node", "rg": "/opt/rg/bin/rg", "srt": srt, "sandbox-exec": "/usr/bin/x"]
        return SandboxRequirements(shell: shell, locate: { missing.contains($0) ? nil : paths[$0] })
    }

    func launcher(
        missing: Set<String> = [], environment: [String: String] = [:]
    ) -> SrtLauncher {
        SrtLauncher(
            requirements: requirements(missing: missing),
            host: SandboxHost(
                home: "/Users/me", darwinTemp: "/var/f/T", darwinCache: "/var/f/C",
                supportDirectory: "/Users/me/support"),
            callerEnvironment: environment)
    }

    var directory: SandboxTaskDirectory {
        SandboxTaskDirectory(root: root.appendingPathComponent("run", isDirectory: true))
    }

    func remove() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(at: root)
    }
}
