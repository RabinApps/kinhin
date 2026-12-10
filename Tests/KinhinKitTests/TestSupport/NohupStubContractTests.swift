import XCTest

@testable import KinhinKit

/// Contract for `NohupStub` against `/usr/bin/nohup`, for what the registration scripts rely on: the command gets its
/// arguments unchanged, its exit status comes back, and it survives SIGHUP.
///
/// The one intentional difference: the real `nohup` also detaches from the console, and exits 127 where it cannot (the
/// `sudo`-started user CI runs under). The stub never tries. Each test checks the stub first, so it is covered on every
/// machine, and skips only the comparison with the real one there.
final class NohupStubContractTests: XCTestCase {
    private var directory: URL!
    private var stub: String!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("nohup-stub-\(UUID().uuidString)")
        _ = try NohupStub.path(installingInto: directory, before: "/usr/bin:/bin")
        stub = directory.appendingPathComponent("nohup").path
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func run(_ nohup: String, _ command: [String]) async throws -> ShellResult {
        try await Shell().run([nohup] + command, cwd: nil, timeout: 10)
    }

    /// The real `nohup`'s answer to `command`, or a skip where it cannot run at all.
    private func real(_ command: [String]) async throws -> ShellResult {
        let result = try await run("/usr/bin/nohup", command)
        if result.exitCode == 127, result.stderr.contains("can't detach from console") {
            throw XCTSkip("the real nohup cannot detach from a console in this session")
        }
        return result
    }

    func testArgumentsArriveUnchanged() async throws {
        let command = ["/usr/bin/printf", "[%s]", "two words", "", "$HOME", "it's"]

        let answer = try await run(stub, command)
        XCTAssertEqual(answer.stdout, "[two words][][$HOME][it's]")

        let real = try await real(command)
        XCTAssertEqual(answer.stdout, real.stdout)
    }

    func testTheCommandsExitStatusComesBack() async throws {
        let command = ["/bin/sh", "-c", "exit 3"]

        let answer = try await run(stub, command)
        XCTAssertEqual(answer.exitCode, 3)

        let real = try await real(command)
        XCTAssertEqual(answer.exitCode, real.exitCode)
    }

    func testTheCommandSurvivesSIGHUP() async throws {
        let command = ["/bin/sh", "-c", "kill -HUP $$; echo survived"]

        let answer = try await run(stub, command)
        XCTAssertEqual(answer.exitCode, 0)
        XCTAssertEqual(answer.stdout, "survived\n")

        let real = try await real(command)
        XCTAssertEqual(answer.exitCode, real.exitCode)
        XCTAssertEqual(answer.stdout, real.stdout)
    }
}
