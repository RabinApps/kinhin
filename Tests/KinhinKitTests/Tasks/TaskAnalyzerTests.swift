import XCTest

@testable import KinhinKit

final class TaskAnalyzerTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-analyze-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func folder(_ files: [String: String], name: String = "project") throws -> URL {
        let root = scratch.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (path, text) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }

    private func file(_ name: String, _ text: String) throws -> URL {
        let url = scratch.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func facts(_ runtime: TaskRuntimeKind, image: String?, baked: Set<String>?) -> TaskImageFacts {
        TaskImageFacts(runtime: runtime, image: image, bakedTools: baked)
    }

    private func analyzer(
        container: TaskImageFacts? = nil, tart: TaskImageFacts? = nil, docker: TaskImageFacts? = nil,
        remote: String? = nil
    ) -> TaskAnalyzer {
        TaskAnalyzer(
            context: TaskAnalyzer.Context(
                container: container, tart: tart ?? facts(.tart, image: "local-macos", baked: nil),
                docker: docker, gitRemote: { _ in remote }))
    }

    // MARK: - Folders

    func testAFolderWithoutARemoteRunsOnThisMacBecauseAVMCannotSeeIt() async throws {
        let root = try folder(["Package.swift": "// swift-tools-version:6.2\nimport PackageDescription\n"])
        let analysis = try await analyzer().analyze(TaskSource.inspect(root))

        XCTAssertEqual(analysis.isolation, .none)
        XCTAssertEqual(analysis.run, "cd '\(root.path)' && swift test")
        XCTAssertEqual(analysis.languages, ["Swift"])
        XCTAssertEqual(analysis.tools.map(\.command), ["swift"])
        XCTAssertTrue(
            analysis.warnings.contains { $0.contains("cannot see a folder") }, "\(analysis.warnings)")
    }

    func testAFolderWithARemoteIsClonedInTheRunnerAndNeedsNoIsolationNone() async throws {
        let root = try folder(["package.json": "{\"scripts\": {\"test\": \"jest\"}}\n", ".nvmrc": "20\n"])
        let analysis = try await analyzer(
            container: facts(.container, image: "kinhin-ci-linux", baked: ["node"]),
            remote: "https://github.com/acme/web.git"
        ).analyze(TaskSource.inspect(root))

        XCTAssertEqual(analysis.isolation, .strict)
        XCTAssertEqual(analysis.runtime, .container)
        XCTAssertEqual(analysis.image, "kinhin-ci-linux")
        XCTAssertEqual(analysis.profile, .node)
        XCTAssertEqual(
            analysis.run,
            "git clone --depth 1 'https://github.com/acme/web.git' repo && cd repo && npm ci && npm test")
        XCTAssertTrue(analysis.network.isEmpty, "a VM cannot enforce a host list")
        XCTAssertEqual(analysis.tools.map(\.command), ["node"])
        XCTAssertEqual(analysis.tools.first?.spec, "node@20")
    }

    func testToolsTheImageDoesNotBakeAreInstalledFirst() async throws {
        let root = try folder(["package.json": "{}\n", ".nvmrc": "20\n"])
        let missing = try await analyzer(
            container: facts(.container, image: "kinhin-ci-linux", baked: []), remote: "git@github.com:acme/web.git"
        ).analyze(TaskSource.inspect(root))
        XCTAssertEqual(
            missing.run.split(separator: "\n").first.map(String.init),
            "kinhin-toolchain install node@20 || exit 1")

        let baked = try await analyzer(
            container: facts(.container, image: "kinhin-ci-linux", baked: ["node"]),
            remote: "git@github.com:acme/web.git"
        ).analyze(TaskSource.inspect(root))
        XCTAssertTrue(baked.run.hasPrefix("git clone"), baked.run)
    }

    func testAnXcodeProjectNeedsAMacImageAndSaysToPrepareOne() async throws {
        let root = try folder(["App.xcodeproj/project.pbxproj": "// project\n"])
        let analysis = try await analyzer(
            container: facts(.container, image: "linux", baked: []), remote: "https://github.com/acme/app.git"
        ).analyze(TaskSource.inspect(root))

        XCTAssertEqual(analysis.runtime, .tart, "a container cannot build an Xcode project")
        XCTAssertEqual(analysis.profile, .xcode)
        XCTAssertTrue(analysis.warnings.contains { $0.contains("Xcode") }, "\(analysis.warnings)")
    }

    func testALinuxHostIsOfferedDocker() async throws {
        let root = try folder(["package.json": "{}\n", ".nvmrc": "20\n"])
        let linux = analyzer(
            docker: facts(.docker, image: "my-ci", baked: []), remote: "https://github.com/acme/web.git")
        let analysis = try await linux.analyze(TaskSource.inspect(root))
        XCTAssertEqual(analysis.runtime, .docker)
        XCTAssertEqual(analysis.image, "my-ci")
        XCTAssertEqual(analysis.isolation, .strict)
        XCTAssertTrue(analysis.run.hasPrefix("kinhin-toolchain install node@20 || exit 1\n"), analysis.run)
        XCTAssertEqual(try analysis.definition().runMode(isMacOSHost: false), .dockerContainer)
        XCTAssertTrue(analysis.yaml().contains("    runtime: docker\n    image: my-ci\n"), analysis.yaml())

        let script = try await analyzer(docker: facts(.docker, image: nil, baked: []))
            .analyze(TaskSource.inspect(try file("a.sh", "#!/bin/bash\nnpm ci\n")))
        XCTAssertEqual(script.runtime, .docker)
        XCTAssertNil(script.image, "no docker: section leaves the default image")
    }

    func testTheHostDecidesWhatIsSuggested() async throws {
        let source = try TaskSource.inspect(try file("a.sh", "#!/bin/bash\nnpm ci\n"))
        let config = try ConfigLoader.parse(
            """
            version: 1
            accounts:
              - {name: gitea, forge: gitea, scope: e2e/demo, instance: "https://git.example.com"}
            docker: {image: my-ci}
            """)
        XCTAssertEqual(TaskAnalyzer.Context.from(config: config, on: .linux).docker?.image, "my-ci")
        for (host, mode) in [(HostOS.linux, TaskRunMode.dockerContainer), (.macOS, .virtualMachine)] {
            for context in [TaskAnalyzer.Context.from(config: config, on: host), .unknown(on: host)] {
                let task = try await TaskAnalyzer(context: context).analyze(source).definition()
                XCTAssertEqual(task.runMode(isMacOSHost: host == .macOS), mode)
            }
        }
        let warnings: [TaskAnalysis.Warning] = [
            .noRemoteFolder, .environmentVariables(["$A"]), .needsFullXcode(image: "i"),
            .fullXcodeNeeded(image: "i", pinnedVersion: nil),
        ]
        for text in warnings.map({ $0.englishDescription(on: .linux) }) {
            XCTAssertTrue(text.contains("this Linux host"), text)
            XCTAssertFalse(text.contains("VM"), text)
        }
    }

    func testAnXcodeProjectOnALinuxHostIsWarnedAboutOnce() async throws {
        let root = try folder(["App.xcodeproj/project.pbxproj": "// project\n"])
        let analysis = try await analyzer(
            docker: facts(.docker, image: "linux", baked: []), remote: "https://github.com/acme/app.git"
        ).analyze(TaskSource.inspect(root))
        XCTAssertEqual(analysis.runtime, .docker)
        XCTAssertNotEqual(analysis.profile, .xcode)
        XCTAssertEqual(analysis.warnings.filter { $0.contains("Xcode") }.count, 1, "\(analysis.warnings)")
    }

    func testAFolderWithNoKnownCommandIsFlagged() async throws {
        let root = try folder(["notes.txt": "hello\n"])
        let analysis = try await analyzer().analyze(TaskSource.inspect(root))

        XCTAssertTrue(analysis.run.hasSuffix("&& true"), analysis.run)
        XCTAssertTrue(analysis.warnings.contains { $0.contains("No build or test command") })
        XCTAssertTrue(analysis.tools.isEmpty)
    }

    // MARK: - Files

    func testAScriptIsCopiedIntoTheTaskAndItsCommandsBecomeTools() async throws {
        let url = try file(
            "check.sh",
            """
            #!/bin/bash
            set -e
            npm ci
            npx jest
            """)
        let analysis = try await analyzer(container: facts(.container, image: "linux", baked: ["node"]))
            .analyze(TaskSource.inspect(url))

        XCTAssertTrue(analysis.run.hasPrefix("# kinhin: copied from \(url.path)"), analysis.run)
        XCTAssertTrue(analysis.run.contains("npx jest"))
        XCTAssertEqual(analysis.languages, ["Shell"])
        XCTAssertEqual(analysis.tools.map(\.command), ["npm", "npx"])
        XCTAssertEqual(analysis.runtime, .container)
        XCTAssertEqual(analysis.profile, .node)
    }

    func testAScriptThatReadsVariablesIsToldTheVMDoesNotInheritThisMacsEnvironment() async throws {
        let url = try file(
            "upload.sh",
            """
            #!/bin/bash
            curl -H "Authorization: Bearer $API_TOKEN" "https://example.com/${REPORT_URL}"
            """)
        let analysis = try await analyzer(container: facts(.container, image: "linux", baked: []))
            .analyze(TaskSource.inspect(url))

        let warning = try XCTUnwrap(analysis.warnings.first { $0.contains("environment variables") })
        XCTAssertTrue(warning.contains("$API_TOKEN"), warning)
        XCTAssertTrue(warning.contains("${REPORT_URL}"), warning)
        XCTAssertTrue(warning.contains("secrets:"), warning)
    }

    func testAScriptWithoutVariablesGetsNoEnvironmentWarning() async throws {
        let url = try file("plain.sh", "#!/bin/bash\nnpm ci\n")
        let analysis = try await analyzer(container: facts(.container, image: "linux", baked: ["node"]))
            .analyze(TaskSource.inspect(url))
        XCTAssertFalse(analysis.warnings.contains { $0.contains("environment variables") }, "\(analysis.warnings)")
    }

    func testAToolTheCatalogCannotInstallAddsNoEmptyInstallLine() async throws {
        let url = try file(
            "backup.sh",
            """
            #!/bin/bash
            set -euo pipefail
            aws s3 cp report.json s3://example/report.json
            """)
        let analysis = try await analyzer(container: facts(.container, image: "linux", baked: []))
            .analyze(TaskSource.inspect(url))

        XCTAssertEqual(analysis.tools.map(\.command), ["aws"])
        XCTAssertNil(analysis.tools.first?.spec, "a Homebrew formula takes no @version, so there is no spec")
        XCTAssertFalse(analysis.run.contains("kinhin-toolchain install"), analysis.run)
    }

    func testAPythonScriptIsReadFromItsShebang() async throws {
        let url = try file(
            "report",
            """
            #!/usr/bin/env python3
            import json
            """)
        let analysis = try await analyzer().analyze(TaskSource.inspect(url))
        XCTAssertEqual(analysis.languages, ["Python"])
    }

    func testABinaryFileIsRefused() throws {
        let url = scratch.appendingPathComponent("blob.bin")
        try Data([0x00, 0x01, 0x02]).write(to: url)
        XCTAssertThrowsError(try TaskAnalyzer.scriptText(at: url)) {
            guard case TaskError.unsupportedSource(_, let problem) = $0 else {
                return XCTFail("unexpected error: \($0)")
            }
            XCTAssertEqual(problem, .binary)
        }
    }

    func testAnOversizeFileIsRefused() throws {
        let url = scratch.appendingPathComponent("big.sh")
        try String(repeating: "echo hi\n", count: TaskAnalyzer.maxScriptBytes).write(
            to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try TaskAnalyzer.scriptText(at: url)) { error in
            guard case TaskError.unsupportedSource(_, let problem) = error else {
                return XCTFail("unexpected error: \(error)")
            }
            guard case .tooLarge(let kib) = problem else { return XCTFail("unexpected problem: \(problem)") }
            XCTAssertEqual(kib, TaskAnalyzer.maxScriptBytes / 1_024)
        }
    }

    func testAMissingSourceSaysSo() {
        XCTAssertThrowsError(try TaskSource.inspect(scratch.appendingPathComponent("absent"))) { error in
            guard case TaskError.unreadableSource = error else { return XCTFail("unexpected error: \(error)") }
        }
    }

    // MARK: - Names and saved tasks

    func testTheSuggestedNameUsesTheCharactersATaskNameAccepts() throws {
        let url = try file("nightly backup!.sh", "echo hi\n")
        XCTAssertEqual(try TaskSource.inspect(url).suggestedName, "nightly-backup")
    }

    func testASavedTasksToolsComeFromItsOwnScriptEvenWhenNoCatalogListsThem() {
        XCTAssertEqual(
            TaskAnalyzer.commands(in: "kinhin-toolchain install node@22\nnpm ci\njq . package.json && docker build ."),
            ["kinhin-toolchain", "npm", "jq", "docker"])
    }

    func testTheDraftPassesTheSameValidationTheConfigUses() async throws {
        let root = try folder(["package.json": "{}\n"])
        let analysis = try await analyzer().analyze(TaskSource.inspect(root))
        let task = try analysis.definition()
        XCTAssertEqual(task.name, analysis.name)
        XCTAssertEqual(task.run, analysis.run)
        XCTAssertEqual(task.isolation, analysis.isolation)
        XCTAssertTrue(analysis.yaml().hasPrefix("tasks:\n  - name: "))
    }
}
