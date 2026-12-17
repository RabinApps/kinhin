import XCTest

@testable import KinhinKit

final class ToolchainImageKeyTests: XCTestCase {
    private func key(_ specs: [String], base: String = "tahoe-base", stacks: [String]? = nil) -> String {
        var toolchains = KinhinConfig.ToolchainsConfig()
        toolchains.specs = specs
        toolchains.stacks = stacks
        return ToolchainImageKey.make(toolchains: toolchains, base: base, platform: .macOS)
    }

    func testOrderAndCaseDoNotMatter() {
        XCTAssertEqual(key(["go@1.22.5", "node@22"]), key(["Node@22", "go@1.22.5"]))
    }

    func testVersionBaseAndStacksChangeTheKey() {
        XCTAssertNotEqual(key(["go@1.22.5"]), key(["go@1.23.4"]))
        XCTAssertNotEqual(key(["go@1.22.5"]), key(["go@1.22.5"], base: "other"))
        XCTAssertNotEqual(key(["node@22"]), key(["node@22"], stacks: ["vercel"]))
    }

    /// Images baked by earlier versions stay valid: the key of a set that shares no cache must never change.
    func testTheKeyOfASetWithoutACacheIsPinned() {
        XCTAssertEqual(key(["go@1.22.5", "node@22"]), "p292606be")
    }

    func testASharedCacheKeyBelongsToOneRepository() {
        func shared(_ repository: String) -> String {
            ToolchainImageKey.make(
                toolchains: .init(specs: ["go@1.22.5"]), base: "tahoe-base", platform: .macOS,
                cacheRepository: repository)
        }
        XCTAssertNotEqual(shared("acme/api"), shared("acme/web"))
        XCTAssertNotEqual(shared("a/b-c"), shared("a-b/c"))
        XCTAssertEqual(shared("acme/api"), shared("Acme/API"))
        XCTAssertNotEqual(shared("acme/api"), key(["go@1.22.5"]))
        // Long enough that a repository cannot pick toolchains until its key equals another's.
        XCTAssertNotNil(shared("acme/api").wholeMatch(of: /p[0-9a-f]{16}/))
    }

    func testShapeAndName() {
        let value = key(["go@1.22.5"])
        XCTAssertEqual(value.count, 9)
        XCTAssertTrue(value.hasPrefix("p"))
        XCTAssertEqual(ToolchainImageKey.imageName(base: "tahoe-base", key: value), "tahoe-base-\(value)")
    }
}
