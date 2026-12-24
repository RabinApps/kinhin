import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The policy of a run as an ephemeral user: its paths are the user's own and absolute, it reaches no host it was not
/// given, and the shared scratch folders stay closed. Nothing here starts `srt`.
final class EphemeralUserPolicyTests: XCTestCase {
    private let home = "/private/var/kinhin-sandbox/runs/_kinhinrun0123abcd"
    private var host: SandboxHost {
        SandboxHost(
            home: home, darwinTemp: "", darwinCache: "", supportDirectory: "/Users/me/support", detached: true)
    }
    private var run: SandboxTaskDirectory {
        SandboxTaskDirectory(root: URL(fileURLWithPath: "\(home)/run/work/run-a", isDirectory: true))
    }

    private func policy(_ profile: SandboxProfile) -> SandboxPolicy {
        .make(
            profile, directory: run, host: host, allowedDomains: [],
            isolatedFrom: ["/private/var/kinhin-sandbox", "/Users/me", "/Users/me/support"])
    }

    func testEveryPathOfEveryProfileIsAbsoluteAndNoneIsEmpty() {
        for profile in SandboxProfile.allCases {
            let policy = policy(profile)
            for path in policy.writable + policy.readable + policy.unreadable + policy.unwritable {
                XCTAssertTrue(path.hasPrefix("/"), "\(profile): \(path)")
                XCTAssertFalse(path.isEmpty, "\(profile)")
            }
        }
    }

    func testTheRunWritesItsOwnHomeAndNoOtherUsersFolder() {
        for profile in SandboxProfile.allCases {
            let writable = policy(profile).writable
            XCTAssertTrue(writable.contains { $0 == run.home.path || $0.hasPrefix(run.home.path + "/") }, "\(profile)")
            XCTAssertFalse(writable.contains { $0 == "/private/var/kinhin-sandbox" }, "\(profile): the sandbox root")
        }
    }

    func testNoHostIsReachableUnlessGiven() throws {
        for profile in SandboxProfile.allCases {
            let settings = try SrtSettings(policy: policy(profile))
            // A profile may name its own registries (node reaches npm); the generic one reaches none.
            if profile == .generic { XCTAssertEqual(settings.network.allowedDomains, [], "generic") }
            XCTAssertEqual(settings.network.deniedDomains, [], "\(profile)")
        }
    }

    func testTheSharedScratchFoldersAreClosed() {
        // macOS also closes /private/tmp/claude; Linux has no /private, so only /tmp/claude is closed there.
        let expected = host.isMacOS ? ["/tmp/claude", "/private/tmp/claude"] : ["/tmp/claude"]
        for profile in SandboxProfile.allCases {
            let unwritable = policy(profile).unwritable
            for folder in expected {
                XCTAssertTrue(unwritable.contains(folder), "\(profile) \(folder)")
            }
        }
    }
}
