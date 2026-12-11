import XCTest

@testable import KinhinKit

final class SandboxPolicyTests: XCTestCase {
    private let host = SandboxHost(
        home: "/Users/me", darwinTemp: "/var/f/T", darwinCache: "/var/f/C", supportDirectory: "/Users/me/support")
    private let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "/work/run1", isDirectory: true))

    private func policy(_ profile: SandboxProfile, domains: [String] = []) -> SandboxPolicy {
        .make(
            profile, directory: directory, host: host, allowedDomains: domains, isolatedFrom: ["/work"])
    }

    func testGenericHasNoNetworkAndWritesOnlyItsOwnDirectories() {
        let policy = policy(.generic)
        XCTAssertEqual(policy.allowedDomains, [])
        XCTAssertEqual(policy.writable, ["/work/run1/work", "/work/run1/home", "/work/run1/tmp"])
        XCTAssertEqual(policy.unwritable, ["/tmp/claude", "/private/tmp/claude"])
        XCTAssertEqual(
            policy.unreadable,
            [
                "/Users/me/.ssh", "/Users/me/Library/Keychains", "/private/tmp/claude", "/Users/me/support", "/work",
            ])
        XCTAssertEqual(policy.readable, ["/work/run1"], "its own run is readable inside the denied work root")
    }

    func testNodeAddsTheRegistryAndTheDarwinTemp() {
        let policy = policy(.node, domains: ["example.com", "registry.npmjs.org"])
        XCTAssertEqual(policy.allowedDomains, ["registry.npmjs.org", "example.com"])
        XCTAssertTrue(policy.writable.contains("/var/f/T"))
        XCTAssertFalse(policy.writable.contains("/var/f/C"))
    }

    func testXcodeOpensTheBuildCachesAndNoNetwork() {
        let policy = policy(.xcode)
        XCTAssertEqual(policy.allowedDomains, [])
        for path in [
            "/work/run1/dd", "/var/f/T", "/var/f/C", "/Users/me/Library/Caches/org.swift.swiftpm",
            "/Users/me/Library/org.swift.swiftpm",
        ] {
            XCTAssertTrue(policy.writable.contains(path), path)
        }
    }

    func testSettingsAlwaysCarryDeniedDomains() throws {
        let settings = try SrtSettings(policy: policy(.generic))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: settings.encoded()) as? [String: Any])
        let network = try XCTUnwrap(json["network"] as? [String: Any])
        XCTAssertEqual(network["deniedDomains"] as? [String], [])
        XCTAssertEqual(network["allowedDomains"] as? [String], [])
        let filesystem = try XCTUnwrap(json["filesystem"] as? [String: Any])
        XCTAssertEqual(
            Set(filesystem.keys), ["denyRead", "allowRead", "allowWrite", "denyWrite", "allowGitConfig"])
        XCTAssertEqual(filesystem["allowGitConfig"] as? Bool, true)
    }

    func testRelativeAndTildePathsAreRefused() {
        var policy = policy(.generic)
        policy.writable.append("~/x")
        XCTAssertThrowsError(try SrtSettings(policy: policy)) {
            XCTAssertEqual($0 as? SandboxError, .relativePath("~/x"))
        }
    }

    func testHostPathsAreAbsoluteOnThisMac() {
        let host = SandboxHost.current()
        #if canImport(Darwin)
            let paths = [host.home, host.darwinTemp, host.darwinCache, host.supportDirectory]
        #else
            let paths = [host.home, host.supportDirectory]
            XCTAssertEqual([host.darwinTemp, host.darwinCache], ["", ""])
        #endif
        for path in paths {
            XCTAssertTrue(path.hasPrefix("/"), path)
            XCTAssertFalse(path.hasSuffix("/"), path)
        }
    }
}
