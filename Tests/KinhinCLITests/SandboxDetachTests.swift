#if canImport(Darwin)
    import Foundation
    import XCTest

    @testable import KinhinKit

    /// `kinhin sandbox detach`, run for real: what it starts, and what that starts, cannot ask `launchd` anything.
    /// Only `managername` is asked, which changes nothing.
    final class SandboxDetachTests: XCTestCase {
        private final class Marker {}

        private func kinhin() throws -> String {
            let binary = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()
                .appendingPathComponent("kinhin").path
            try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: binary), "no built kinhin at \(binary)")
            return binary
        }

        private func run(_ argv: [String], input: String? = nil) async throws -> ShellResult {
            try await Shell().run(argv, input: Data((input ?? "").utf8), cwd: URL(fileURLWithPath: "/"), timeout: 60)
        }

        func testNothingItStartsReachesLaunchd() async throws {
            let ask = "/bin/launchctl managername"
            let control = try await run(["/bin/bash", "-c", ask])
            try XCTSkipUnless(control.succeeded, "this run cannot reach launchd to begin with: \(control.stderr)")
            let detached = try await run(
                [try kinhin(), "sandbox", "detach", "/bin/bash", "-c", "/bin/sh -c '\(ask)' || echo refused"])
            XCTAssertEqual(detached.exitCode, 0, detached.stderr)
            XCTAssertEqual(detached.stdout, "refused\n", detached.stderr)
        }

        /// As a sandbox run does it: the first shell reads up to the `exec`, the detached one reads the rest.
        func testTheDetachedShellReadsTheRestOfTheScript() async throws {
            let script = "echo first\nexec '\(try kinhin())' sandbox detach /bin/bash -s\necho second\n"
            let result = try await run(["/bin/bash", "--noprofile", "--norc", "-s"], input: script)
            XCTAssertEqual(result.stdout, "first\nsecond\n", result.stderr)
        }

        func testARelativeProgramIsRefused() async throws {
            let result = try await run([try kinhin(), "sandbox", "detach", "bash"])
            XCTAssertEqual(result.exitCode, 98)
            XCTAssertTrue(result.stderr.contains("full path"), result.stderr)
        }
    }
#endif
