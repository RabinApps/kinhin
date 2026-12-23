import KinhinKit
import XCTest

@testable import kinhin_app

/// The Isolation page's switch for tasks sandboxed as the user's own account.
@MainActor
final class IsolationModelOwnUserTests: XCTestCase {
    private final class Setting: @unchecked Sendable {
        var allowed = false
        var asked: [Bool] = []
    }

    private func makeModel(_ setting: Setting, fails: Bool = false) -> IsolationModel {
        let model = IsolationModel()
        model.configURL = FileManager.default.temporaryDirectory.appendingPathComponent("none-\(UUID().uuidString)")
        model.probe = { [] }
        model.sandboxUserProbe = { throw CancellationError() }
        model.ownUserProbe = { setting.allowed }
        model.changeOwnUser = { allowed in
            setting.asked.append(allowed)
            if fails { throw SandboxError.separateUser("cancelled") }
            setting.allowed = allowed
        }
        return model
    }

    func testItIsOffUntilAnAdministratorAllowsIt() async {
        let setting = Setting()
        let model = makeModel(setting)
        await model.reload()
        XCTAssertFalse(model.ownUserAllowed)

        await model.setOwnUser(allowed: true)
        XCTAssertEqual(setting.asked, [true])
        XCTAssertTrue(model.ownUserAllowed)
        XCTAssertNil(model.ownUserStatus)

        await model.setOwnUser(allowed: true)
        XCTAssertEqual(setting.asked, [true], "no second prompt for what is already so")
        await model.setOwnUser(allowed: false)
        XCTAssertFalse(model.ownUserAllowed)
    }

    func testACancelledPromptLeavesItOffAndSaysSo() async {
        let setting = Setting()
        let model = makeModel(setting, fails: true)
        await model.setOwnUser(allowed: true)
        XCTAssertFalse(model.ownUserAllowed, "the switch shows what the file says, not what was asked")
        XCTAssertEqual(model.ownUserStatus?.style, .error)
        XCTAssertFalse(model.changingOwnUser)
    }

    func testAChangeMadeInTerminalShowsWhenTheAppComesBack() async {
        let setting = Setting()
        let model = makeModel(setting)
        await model.reload()
        setting.allowed = true
        await model.checkSandboxUser()
        XCTAssertTrue(model.ownUserAllowed)
    }
}
