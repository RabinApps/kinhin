#if os(Linux)
    import XCTest

    @testable import KinhinKit

    /// What kinhin decides by itself on a Linux host, with no platform named. These read the real host's defaults, so
    /// they run on a Linux host only; `scripts/linux-test.sh --linux-host` runs them.
    final class LinuxHostDefaultsTests: XCTestCase {
        func testOnlyDockerRunsHere() {
            XCTAssertEqual(RuntimeID.platformDefault(), .docker)
            XCTAssertEqual(RuntimeID.allCases.filter { $0.isAvailable() }, [.docker])
            XCTAssertFalse(DockerRuntime(image: "i").isMacOSHost)
        }

        func testTasksAreJudgedByLinuxRules() {
            func mode(_ isolation: TaskIsolation, _ runtime: TaskRuntimeKind?) -> TaskRunMode {
                TaskDefinition(name: "t", run: "true", runtime: runtime, isolation: isolation).runMode
            }
            XCTAssertEqual(mode(.strict, .docker), .dockerContainer)
            XCTAssertEqual(mode(.shared, .docker), .dockerContainer)
            XCTAssertEqual(mode(.shared, .sandboxed), .sandboxed)
            XCTAssertEqual(mode(.strict, .sandboxed), .unavailable)
            for runtime in [nil, TaskRuntimeKind.tart, .container] {
                XCTAssertEqual(mode(.strict, runtime), .unavailable)
            }
        }

        func testMessagesDoNotCallThisHostAMac() {
            let messages = [
                TaskDefinition(name: "t", run: "true", isolation: .none).runsIn, LocalWorkflowRunner.isolationNotice,
                TaskInstanceSlots.explanation(of: .total(running: 1, limit: 1)),
                TaskRuntimeProblem.noRoom(bindingConstraint: "cpu").englishDescription,
                TaskError.isolationUnavailable(.strict, isMacOSHost: false).localizedDescription,
            ]
            for message in messages {
                XCTAssertTrue(message.contains("this Linux host"), message)
                XCTAssertFalse(message.contains("Mac"), message)
            }
        }

        func testSecretsAreNotSaidToBeInAKeychain() {
            XCTAssertEqual(KeychainTokenStore.place, "the token file")
            let missing = TaskError.secretMissing(env: "A", item: "a").localizedDescription
            XCTAssertFalse(missing.contains("Keychain"), missing)
        }

        func testAnalyzeSuggestsATaskThisHostCanRun() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-\(UUID().uuidString).sh")
            try "#!/bin/bash\nnpm ci\n".write(to: url, atomically: true, encoding: .utf8)
            defer { XCTAssertNoThrow(try FileManager.default.removeItem(at: url)) }
            let config = try ConfigLoader.parse(
                """
                version: 1
                accounts:
                  - {name: gitea, forge: gitea, scope: e2e/demo, instance: "https://git.example.com"}
                docker: {image: my-ci}
                """)
            XCTAssertEqual(TaskAnalyzer.Context.from(config: config).docker?.image, "my-ci")
            for context in [TaskAnalyzer.Context.from(config: config), .unknown] {
                let analysis = try await TaskAnalyzer(context: context).analyze(TaskSource.inspect(url))
                XCTAssertEqual(try analysis.definition().runMode, .dockerContainer)
            }
            let warnings: [TaskAnalysis.Warning] = [
                .noRemoteFolder, .environmentVariables(["$A"]), .needsFullXcode(image: "i"),
                .fullXcodeNeeded(image: "i", pinnedVersion: nil),
            ]
            for text in warnings.map(\.englishDescription) {
                XCTAssertTrue(text.contains("this Linux host"), text)
                XCTAssertFalse(text.contains("VM"), text)
            }
        }

        func testTheSandboxUsesBubblewrapAndLinuxFolders() async throws {
            XCTAssertFalse(SandboxHost.current().isMacOS)
            let checks = try await SandboxRequirements(locate: { _ in nil }).probe().checks.map(\.name)
            XCTAssertTrue(checks.contains("bubblewrap"), "\(checks)")
            XCTAssertFalse(checks.contains("sandbox-exec"), "\(checks)")
            XCTAssertTrue(SandboxRequirements.installCommand.contains("bubblewrap"))
            XCTAssertNotNil(SandboxReadRules.refusal(of: "/home", home: "/home/me", supportDirectory: "/home/me/s"))
        }
    }
#endif
