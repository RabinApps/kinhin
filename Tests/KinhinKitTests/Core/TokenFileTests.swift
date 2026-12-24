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

    func testTheSaveMessageSaysWhetherTheFileIsEncrypted() throws {
        var file = TokenFile.forService("test", directory: directory)
        file.environment = [:]
        try file.set("value-1", account: "task:a")
        XCTAssertTrue(KeychainTokenStore.savedPlace(in: file).contains("not encrypted"))
        XCTAssertTrue(try String(contentsOf: file.url, encoding: .utf8).contains("value-1"))
        file.environment = [TokenFile.keyEnvironmentName: "s3cret"]
        try file.set("value-2", account: "task:b")
        XCTAssertEqual(KeychainTokenStore.savedPlace(in: file), "the token file (encrypted)")
        let stored = try String(contentsOf: file.url, encoding: .utf8)
        XCTAssertFalse(stored.contains("value-1") || stored.contains("value-2"), "the older secret is encrypted too")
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

    func testEncryptsWithAKeyMigratesPlainFilesAndNeverDowngrades() throws {
        var file = TokenFile.forService("test", directory: directory)
        try file.set("one", account: "github-pat")
        XCTAssertTrue(try String(contentsOf: file.url, encoding: .utf8).contains("\"one\""))

        file.environment = [TokenFile.keyEnvironmentName: "s3cret"]
        XCTAssertEqual(try file.entries(), ["github-pat": "one"])
        try file.set("two", account: "gitea-pat")
        let text = try String(contentsOf: file.url, encoding: .utf8)
        // Quoted: random base64 can spell a short word, but holds no quotation mark.
        XCTAssertFalse(text.contains("\"one\"") || text.contains("\"two\"") || text.contains("github-pat"), text)
        XCTAssertTrue(text.contains("AES-256-GCM"))
        XCTAssertEqual(try file.entries(), ["github-pat": "one", "gitea-pat": "two"])
        XCTAssertEqual(try permissions(file.url), 0o600)

        var wrong = file
        wrong.environment = [TokenFile.keyEnvironmentName: "other"]
        XCTAssertThrowsError(try wrong.entries())
        var keyless = file
        keyless.environment = [:]
        XCTAssertThrowsError(try keyless.entries())
        XCTAssertThrowsError(try keyless.set("three", account: "x"))
        XCTAssertEqual(try file.entries()["gitea-pat"], "two")
    }

    func testReadsTheKeyFromAFileOrASystemdCredential() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let keyFile = directory.appendingPathComponent("key")
        try Data("filekey\n".utf8).write(to: keyFile)
        var file = TokenFile.forService("test", directory: directory)
        file.environment = [TokenFile.keyFileEnvironmentName: keyFile.path]
        try file.set("one", account: "a")
        var viaCredential = TokenFile.forService("test", directory: directory)
        let credentials = directory.appendingPathComponent("creds")
        try FileManager.default.createDirectory(at: credentials, withIntermediateDirectories: true)
        try Data("filekey".utf8).write(to: credentials.appendingPathComponent(TokenFile.credentialName))
        viaCredential.environment = ["CREDENTIALS_DIRECTORY": credentials.path]
        XCTAssertEqual(try viaCredential.entries(), ["a": "one"])
    }
}
