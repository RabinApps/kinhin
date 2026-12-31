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

    private static let hostile = [
        "", "plain", "with space", "it's", "''", "'", "\"", "a\\", "\\'", "$HOME", "$(id)", "`id`", "a; id",
        "line1\nline2",
        "trailing\n", "a\r\nb", "*", "~", "!!", "é", "🏃🏽",
        // A combining mark joins the character before it into one `Character`; the shell still sees the quote.
        "'\u{301}; id; '\u{301}", "\"\u{301}; id; \"\u{301}", "$\u{301}", "$(id)\u{301}", "`\u{301}id`\u{301}",
        "\\\u{301}",
    ]

    /// Runs `printf` on an already-quoted word in each shell kinhin's scripts run under. The script goes in on stdin:
    /// Foundation decomposes accents in a process's arguments on macOS.
    private func printed(_ word: String) async throws -> [String] {
        let script = Data("printf '%s|' \(word)\n".utf8)
        var outputs: [String] = []
        for shell in ["/bin/sh", "/bin/bash"] {
            let result = try await Shell().run([shell, "-s"], input: script, cwd: nil, timeout: 30)
            outputs.append(result.stdout)
        }
        return outputs
    }

    func testSingleQuotedValuesComeBackUnchanged() async throws {
        for value in Self.hostile {
            let outputs = try await printed(ShellWord.singleQuoted(value))
            for output in outputs {
                XCTAssertEqual(Array(output.utf8), Array((value + "|").utf8), value.debugDescription)
            }
        }
    }

    func testDoubleQuoteSafeValuesComeBackUnchangedInsideDoubleQuotes() async throws {
        for value in Self.hostile {
            let outputs = try await printed("\"\(ShellWord.doubleQuoteSafe(value))\"")
            for output in outputs {
                XCTAssertEqual(Array(output.utf8), Array((value + "|").utf8), value.debugDescription)
            }
        }
    }
}
