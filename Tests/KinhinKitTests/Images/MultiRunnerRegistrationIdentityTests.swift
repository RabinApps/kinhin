import XCTest

@testable import KinhinKit

/// Slots 2..N copy a configured template, so they must drop slot 1's identity before the cleanup remove runs.
final class MultiRunnerRegistrationIdentityTests: XCTestCase {
    /// The shared layout (`isolatedUsers: false`): slots 2..N copy slot 1's template, which is the path the copy
    /// and its identity strip live in. Guests with several runners default to one Unix user per runner
    /// (`isolatedUsers: true`, see `RunnerUserIsolationTests`), which never copies a configured template.
    private func registrationScript(runnerCount: Int) -> String {
        RunnerBootstrap.registrationScript(
            configureURL: "https://github.com/acme/widgets", token: "TOKEN", labels: ["x"], ephemeral: true,
            name: "kinhin-1", runnerCount: runnerCount, isolatedUsers: false)
    }

    /// The block for one slot: its `# Runner N of M.` header up to the next slot's header (or the end).
    private func block(forSlot slot: Int, ofCount count: Int, in lines: [String]) throws -> [String] {
        let header = try XCTUnwrap(
            lines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "# Runner \(slot) of \(count)." },
            "no header for runner \(slot) of \(count)")
        let rest = lines[(header + 1)...]
        let end = rest.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("# Runner ") } ?? lines.endIndex
        return Array(lines[header..<end])
    }

    func testDensityCopiesDropTheInheritedIdentityBeforeTheCleanupRemove() throws {
        let lines = registrationScript(runnerCount: 3).split(separator: "\n").map(String.init)

        for slot in 2...3 {
            let block = try block(forSlot: slot, ofCount: 3, in: lines)
            let copy = try XCTUnwrap(block.firstIndex { $0.contains("cp -a ~/actions-runner/.") })
            let strip = try XCTUnwrap(
                block.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("rm -f ") })
            let remove = try XCTUnwrap(block.firstIndex { $0.contains("./config.sh remove") })

            XCTAssertLessThan(copy, strip, "slot \(slot) must strip the identity the copy inherited")
            XCTAssertLessThan(strip, remove, "slot \(slot) must strip it before config.sh remove can use it")

            let dir = "~/actions-runner-\(slot)"
            XCTAssertEqual(
                block[strip].trimmingCharacters(in: .whitespaces),
                """
                rm -f \(dir)/.runner \(dir)/.runner_migrated \(dir)/.credentials \
                \(dir)/.credentials_migrated \(dir)/.credentials_rsaparams
                """)
        }

        XCTAssertFalse(
            registrationScript(runnerCount: 1).contains("rm -f "),
            "the classic single-runner script copies nothing and strips nothing")
    }
}
