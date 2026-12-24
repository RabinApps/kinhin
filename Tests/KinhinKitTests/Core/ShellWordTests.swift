import XCTest

@testable import KinhinKit

/// Commands kinhin prints for someone to run: a name from a repository stays one literal word.
final class ShellWordTests: XCTestCase {
    func testOrdinaryNamesAndPathsAreLeftAlone() {
        for word in ["CI", "acme/widgets@CI", "/Volumes/Storage", ".github/workflows/ci-2.yml", "a:b+c,d_e"] {
            XCTAssertEqual(ShellWord.quoted(word), word)
        }
        XCTAssertEqual(ShellWord.quoted(""), "''")
        XCTAssertEqual(ShellWord.quoted("Build and Test"), "'Build and Test'")
    }

    func testAShellReadsAHostileNameAsOneLiteralWord() async throws {
        let canary = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-word-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: canary) }
        let touch = "touch \(canary.path)"
        for name in [
            "CI$(\(touch))", "CI`\(touch)`", "CI;\(touch)", "CI'$(\(touch))'", "CI\n\(touch)", "CI & \(touch)",
            "CI\"$(\(touch))\"", "<owner/repo>@CI", "~", "*", "é",
        ] {
            let result = try await Shell().run(
                ["/bin/sh", "-c", "printf '%s|' \(ShellWord.quoted(name))"], cwd: nil, timeout: 30)
            XCTAssertEqual(result.stdout, name + "|")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: canary.path), "a name ran")
    }
}
