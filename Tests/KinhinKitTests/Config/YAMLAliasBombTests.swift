import XCTest
import Yams

@testable import KinhinKit
@testable import KinhinTestSupport

/// A "billion laughs" document: nested anchors that each reference the one before nine times. It is a few hundred
/// bytes, and expands to 9^depth scalars if anything walks or serializes it fully.
final class YAMLAliasBombTests: XCTestCase {
    /// The bomb as the elements of one flow sequence, so it can sit under an allowed key.
    static func bombItems(depth: Int, fanOut: Int = 9) -> String {
        var items = ["&l0 [\(Array(repeating: "\"x\"", count: fanOut).joined(separator: ","))]"]
        for level in 1..<depth {
            items.append("&l\(level) [\(Array(repeating: "*l\(level - 1)", count: fanOut).joined(separator: ","))]")
        }
        return items.joined(separator: ", ")
    }

    private func elapsed(_ body: () throws -> Void) -> String {
        let start = Date()
        var outcome = "ok"
        do { try body() } catch { outcome = "threw" }
        return "\(outcome) \(Date().timeIntervalSince(start))s"
    }

    func testARepoFileAliasBombIsRefusedQuickly() {
        // 9 references per level, 8 levels: ~43M scalars if expanded; the text is under 400 bytes.
        let items = Self.bombItems(depth: 8)
        let start = Date()
        XCTAssertThrowsError(try ProjectFileLoader.parse(Data("toolchains:\n  specs: [\(items)]\n".utf8))) {
            XCTAssertTrue("\($0)".contains("too deeply nested or has too many"), "\($0)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2, "must be bounded, not exponential")
    }

    func testARepoFileBombAtTheSizeCapIsRefusedQuickly() {
        // Fill the 16 KB cap with levels of two references each: 2^levels expansion.
        var items = ["&l0 [\"x\",\"x\"]"]
        var level = 1
        while items.joined(separator: ", ").utf8.count < ProjectFileLoader.maxBytes - 200 {
            items.append("&l\(level) [*l\(level - 1),*l\(level - 1)]")
            level += 1
        }
        let data = Data("toolchains:\n  specs: [\(items.joined(separator: ", "))]\n".utf8)
        XCTAssertLessThanOrEqual(data.count, ProjectFileLoader.maxBytes)
        let start = Date()
        XCTAssertThrowsError(try ProjectFileLoader.parse(data))
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }

    func testDeepNestingInARepoFileIsRefused() {
        let deep = String(repeating: "[", count: 3000) + String(repeating: "]", count: 3000)
        XCTAssertThrowsError(try ProjectFileLoader.parse(Data("toolchains:\n  specs: [\(deep)]\n".utf8)))
    }

    func testOrdinaryRepoFilesStillFit() throws {
        let file = "toolchains:\n  specs: [node@22, go@1.22.5, python@3.13]\n"
        XCTAssertNoThrow(try ProjectFileLoader.parse(Data(file.utf8)))
    }

    func testAnAliasBombInConfigYamlIsRefusedQuickly() {
        let items = Self.bombItems(depth: 8)
        let start = Date()
        XCTAssertThrowsError(try ConfigLoader.parse("labels: [self-hosted, \(items)]\n", host: .macOS()))
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
