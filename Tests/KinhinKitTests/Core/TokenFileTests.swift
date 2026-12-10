import XCTest

@testable import KinhinKit

/// The Linux token store; plain file code, so it runs on macOS too.
final class TokenFileTests: XCTestCase {
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    private func permissions(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try XCTUnwrap(attributes[.posixPermissions] as? NSNumber).intValue
    }

    func testStoresReplacesAndRemovesTokensInAnOwnerOnlyFile() throws {
        let file = TokenFile.forService("test", directory: directory)
        XCTAssertEqual(try file.entries(), [:])
        try file.set("one", account: "github-pat")
        try file.set("two", account: "gitea-pat")
        try file.set("three", account: "github-pat")
        XCTAssertEqual(try file.entries(), ["github-pat": "three", "gitea-pat": "two"])
        XCTAssertEqual(try permissions(file.url), 0o600)
        try file.set(nil, account: "gitea-pat")
        XCTAssertEqual(try file.entries(), ["github-pat": "three"])
    }

    func testTightensALooseFileAndNeverOverwritesAMalformedOne() throws {
        let file = TokenFile.forService("test", directory: directory)
        try file.set("one", account: "github-pat")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.url.path)
        _ = try file.entries()
        XCTAssertEqual(try permissions(file.url), 0o600)
        try Data("not json".utf8).write(to: file.url)
        XCTAssertThrowsError(try file.entries())
        XCTAssertThrowsError(try file.set("two", account: "github-pat"))
        XCTAssertEqual(try String(contentsOf: file.url, encoding: .utf8), "not json")
    }
}
