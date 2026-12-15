import XCTest

@testable import KinhinKit

#if canImport(Darwin)
    /// Pins the fake's reads to the live system's, on accounts every Mac has. The changes need root and are not run.
    final class FakeSandboxUserSystemContractTests: XCTestCase {
        private func fake() -> FakeSandboxUserSystem {
            let fake = FakeSandboxUserSystem()
            fake.change {
                $0.users["root"] = SandboxAccountRecord(uid: 0, gid: 0, home: "/var/root /private/var/root")
                $0.groups["admin"] = 80
                $0.items["/private/etc"] = SandboxFileItem(kind: .directory, owner: 0, group: 0, mode: 0o755)
            }
            return fake
        }

        func testBothAnswerTheSameReads() throws {
            for system in [fake() as any SandboxUserSystem, LiveSandboxUserSystem()] {
                XCTAssertEqual(try system.userRecord("root")?.uid, 0)
                XCTAssertNil(try system.userRecord("_kinhin_no_such_user"))
                XCTAssertEqual(try system.groupID("admin"), 80)
                XCTAssertNil(try system.groupID("_kinhin_no_such_group"))
                XCTAssertTrue(system.isIDTaken(0))
                XCTAssertEqual(system.item(at: "/private/etc")?.kind, .directory)
                XCTAssertEqual(system.item(at: "/private/etc")?.owner, 0)
                XCTAssertNil(system.item(at: "/private/etc/kinhin-no-such-file"))
                XCTAssertThrowsError(try system.read("/private/etc/kinhin-no-such-file"))
            }
        }

        func testTheLiveSystemChangesNothingWithoutRoot() throws {
            try XCTSkipIf(geteuid() == 0, "running as root")
            let system = LiveSandboxUserSystem()
            XCTAssertThrowsError(try system.perform(.createGroup(name: "_kinhinsb", gid: 450)))
            XCTAssertNil(try system.groupID("_kinhinsb_contract"))
        }
    }
#endif
