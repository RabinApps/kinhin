import XCTest

@testable import KinhinKit

/// A task VM or container is not trusted: what it sends back for artifacts must not write or run anything on this Mac.
final class VMTaskHostileGuestTests: XCTestCase {
    func testForgedListingsCannotNameAFileOutsideTheDestination() {
        let names = ["./../a", "./b/../../a", "./b//a", "./", "./.", "/etc/a", "~/a", "a"]
        let listing = "MARK" + names.map { "1 \($0)\0" }.joined()
        // `~/a` has no `./` prefix either, so nothing survives.
        XCTAssertEqual(VMTaskExecution.parseListing(listing, marker: "MARK").map(\.path), [])
        XCTAssertTrue(VMTaskExecution.parseListing("1 ./a\0", marker: "MARK").isEmpty, "output before the marker")
    }

    /// A name listed twice, once with a huge size, must neither overflow the transfer limit nor be fetched twice.
    func testAFileListedTwiceCountsOnce() {
        let listing = "MARK0 ./a\0\(Int.max) ./a\0"
        let files = VMTaskExecution.parseListing(listing, marker: "MARK")
        XCTAssertEqual(files.map(\.path), ["a"])
        let selected = VMTaskExecution.select(files, matching: ["*"])
        XCTAssertEqual(selected, ["a"])
        XCTAssertLessThan(VMTaskExecution.transferLimit(files, selected: selected, marker: "MARK"), 2 * 1_024 * 1_024)
    }

    /// Swift's `Character` joins a `/` to a combining mark after it or a prepend scalar before it, which hid the `..`
    /// from a split on characters. The filesystem splits on the byte.
    func testCombiningMarksCannotHideAParentComponent() {
        let names = [
            "dist/p\u{600}/../../\u{301}q\u{600}/../x", "a/\u{301}/../../x", "a\u{600}/../../x", "../\u{301}x/..",
            "/\u{301}etc/x", "a//\u{301}b", "a\nb", "a\u{1}b", "a\u{7f}", "a\u{85}b",
        ]
        let listing = "MARK" + names.map { "1 ./\($0)\0" }.joined()
        XCTAssertEqual(VMTaskExecution.parseListing(listing, marker: "MARK").map(\.path), [])
        let fine = "MARK1 ./caf\u{e9}/\u{301}x\0"
        XCTAssertEqual(VMTaskExecution.parseListing(fine, marker: "MARK").map(\.path), ["caf\u{e9}/\u{301}x"])
    }

    /// File names go back into a script that runs in the guest; a name must stay a name.
    func testShellSyntaxInAFileNameIsNotRun() async throws {
        let home = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }  // temp files
        let work = home.appendingPathComponent("kinhin-task", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let names = ["$(touch pwned)", "`touch pwned`", "'; touch pwned; '", "-rf", "a\nb"]
        for name in names { try Data("x".utf8).write(to: work.appendingPathComponent(name)) }
        let result = try await Shell().run(
            ["/usr/bin/env", "-i", "HOME=\(home.path)", "PATH=/usr/bin:/bin", "/bin/sh", "-s"],
            input: Data(VMTaskExecution.fetchScript(names, marker: "MARK").utf8), cwd: nil, timeout: 30)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(result.stdout.components(separatedBy: "MARK").count, names.count + 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: work.appendingPathComponent("pwned").path))
    }
}
