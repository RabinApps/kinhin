import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// What the Fleet capacity card says about "Jobs per VM" above 1 under `strict` isolation.
@MainActor
final class CapacityStrictSharingTests: XCTestCase {
    private func makeModel(forge: String = "github", extra: String = "") throws -> CapacityModel {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-strict-sharing-\(UUID().uuidString).yaml")
        try """
        accounts:
          - name: acct
            forge: \(forge)
            scope: acme
        \(extra)
        """.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let model = CapacityModel()
        model.configURL = url
        model.reload()
        XCTAssertNotNil(model.draft, model.status.text)
        return model
    }

    private func stageJobsPerVM(_ count: Int, in model: CapacityModel) {
        model.set("runners-per-vm", to: count, in: 1...8, make: GeneralConfigEditor.Field.runnersPerVM)
    }

    func testOneJobPerVMSaysNothingAndAStagedNumberSaysItBeforeApply() throws {
        let model = try makeModel()
        XCTAssertNil(model.strictSharing)

        stageJobsPerVM(3, in: model)
        XCTAssertEqual(model.strictSharing, .macOSVMs)
        XCTAssertEqual(try ConfigLoader.load(from: model.configURL).runnersPerVM, 1, "nothing is written before Apply")

        stageJobsPerVM(1, in: model)
        XCTAssertNil(model.strictSharing)
    }

    func testANumberAlreadyInTheFileIsExplainedOnLoadAndAfterApply() throws {
        let model = try makeModel(extra: "runners_per_vm: 2")
        XCTAssertEqual(model.strictSharing, .macOSVMs)
        stageJobsPerVM(4, in: model)
        model.applyPending()
        XCTAssertFalse(model.hasPendingChanges)
        XCTAssertEqual(model.strictSharing, .macOSVMs)
        XCTAssertEqual(try ConfigLoader.load(from: model.configURL).runnersPerVM, 4)
    }

    func testAnAccountThatCannotShareAStrictVMIsNamed() throws {
        let model = try makeModel(forge: "gitlab", extra: "runners_per_vm: 2")
        let sharing = try XCTUnwrap(model.strictSharing)
        guard case .heldByAccounts(let accounts) = sharing else { return XCTFail("\(sharing)") }
        XCTAssertEqual(accounts.map(\.name), ["acct"])
        let message = FleetCapacityCard.message(for: sharing)
        XCTAssertTrue(message.contains("acct (\(ForgeID.gitlab.displayName))"), message)
    }

    func testAFleetOfLinuxVMsIsHeldAtOne() throws {
        let linux = try XCTUnwrap(TartBaseImage.curatedLinux.first?.reference)
        let model = try makeModel(extra: "base_image: \(linux)\nrunners_per_vm: 2")
        XCTAssertEqual(model.strictSharing, .noMacOSVM)
    }

    func testSharedIsolationSaysNothing() throws {
        let model = try makeModel(extra: "isolation: shared\nrunners_per_vm: 2")
        XCTAssertNil(model.strictSharing)
    }
}
