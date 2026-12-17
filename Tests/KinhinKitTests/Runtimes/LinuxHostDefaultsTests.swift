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

        func testAnalyzeSuggestsDocker() {
            XCTAssertEqual(TaskAnalyzer.Context.unknown().docker?.runtime, .docker)
            XCTAssertTrue(TaskAnalysis.Warning.noRemoteFolder.englishDescription.contains("A Docker container"))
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
